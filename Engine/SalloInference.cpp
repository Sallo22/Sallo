#include "SalloInference.h"

#ifdef __APPLE__
#include <llama/llama.h>
#include <llama/mtmd.h>
#include <llama/mtmd-helper.h>
#else
#include "llama.h"
#include "ggml-backend.h"
#include "mtmd.h"
#include "mtmd-helper.h"
#endif

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <memory>
#include <new>
#include <string>
#include <vector>

struct SalloModel {
    llama_model *weights;
};

struct SalloCancellation {
    std::atomic<bool> requested{false};
};

static bool cancelled(void *state) {
    return static_cast<SalloCancellation *>(state)->requested.load(std::memory_order_relaxed);
}

namespace {
struct LogTarget {
    char *text;
    size_t capacity;
};
thread_local LogTarget log_target{nullptr, 0};

class ScopedLog {
public:
    ScopedLog(char *text, size_t capacity) : previous_(log_target) {
        log_target = {text, capacity};
        if (text && capacity) text[0] = '\0';
    }
    ~ScopedLog() { log_target = previous_; }
private:
    LogTarget previous_;
};

void record_error(const char *text) {
    auto [out, capacity] = log_target;
    if (!out || capacity < 2 || !text) return;
    const auto used = std::strlen(out);
    if (used < capacity - 1) {
        std::snprintf(out + used, capacity - used, "%s", text);
    }
}

void llama_log(ggml_log_level level, const char *text, void *) {
    if (level == GGML_LOG_LEVEL_ERROR) record_error(text);
    std::fputs(text, stderr);
}
} // namespace

SalloModel *sallo_open(const char *path, int32_t metal, SalloCancellation *cancellation) {
    return sallo_open_diagnostic(path, metal, cancellation, nullptr, 0);
}

SalloModel *sallo_open_diagnostic(const char *path, int32_t metal, SalloCancellation *cancellation,
                                  char *diagnostic, size_t diagnostic_size) {
    ScopedLog log(diagnostic, diagnostic_size);
    if (!path || (cancellation && cancelled(cancellation))) return nullptr;
    static const bool initialized = [] {
        llama_log_set(llama_log, nullptr);
        llama_backend_init();
#ifndef __APPLE__
        ggml_backend_load_all();
#endif
        return true;
    }();
    (void)initialized;
    if (metal && !llama_supports_gpu_offload()) {
        record_error("GPU backend unavailable.");
        return nullptr;
    }
    auto params = llama_model_default_params();
    params.n_gpu_layers = metal ? 99 : 0;
    params.load_mode = LLAMA_LOAD_MODE_MMAP;
    if (cancellation) {
        params.progress_callback = [](float, void *state) { return !cancelled(state); };
        params.progress_callback_user_data = cancellation;
    }
    auto *weights = llama_model_load_from_file(path, params);
    if (!weights) return nullptr;
    auto *model = new (std::nothrow) SalloModel{weights};
    if (!model) {
        record_error("Out of memory allocating model handle.");
        llama_model_free(weights);
    }
    return model;
}

void sallo_close(SalloModel *model) {
    if (!model) return;
    llama_model_free(model->weights);
    delete model;
}

SalloCancellation *sallo_cancellation_new(void) {
    return new (std::nothrow) SalloCancellation;
}

void sallo_cancel(SalloCancellation *cancellation) {
    cancellation->requested.store(true, std::memory_order_relaxed);
}

int32_t sallo_is_cancelled(SalloCancellation *cancellation) {
    return cancellation && cancelled(cancellation);
}

void sallo_cancellation_free(SalloCancellation *cancellation) {
    delete cancellation;
}

template<typename Decode>
static SalloStatus generate(llama_context *ctx, const llama_vocab *vocab, int32_t budget,
                            SalloCancellation *cancellation, SalloChunk chunk, void *user,
                            Decode next) {
    std::unique_ptr<llama_sampler, decltype(&llama_sampler_free)> sampler(
        llama_sampler_chain_init(llama_sampler_chain_default_params()), llama_sampler_free);
    if (!sampler) return SALLO_ENGINE_ERROR;
    llama_sampler_chain_add(sampler.get(), llama_sampler_init_top_k(30));
    llama_sampler_chain_add(sampler.get(), llama_sampler_init_top_p(0.9f, 1));
    llama_sampler_chain_add(sampler.get(), llama_sampler_init_temp(0.48f));
    llama_sampler_chain_add(sampler.get(), llama_sampler_init_dist(LLAMA_DEFAULT_SEED));
    std::vector<char> piece(256);

    for (int32_t index = 0; index < budget; ++index) {
        if (cancelled(cancellation)) return SALLO_CANCELLED;
        auto token = llama_sampler_sample(sampler.get(), ctx, -1);
        if (llama_vocab_is_eog(vocab, token)) break;
        auto length = llama_token_to_piece(vocab, token, piece.data(), static_cast<int32_t>(piece.size()), 0, false);
        if (length < 0) {
            piece.resize(-length);
            length = llama_token_to_piece(vocab, token, piece.data(), static_cast<int32_t>(piece.size()), 0, false);
        }
        if (length < 0) return SALLO_ENGINE_ERROR;
        if (length > 0) chunk(reinterpret_cast<const uint8_t *>(piece.data()), length, user);
        if (cancelled(cancellation)) return SALLO_CANCELLED;
        if (index + 1 == budget) break;
        const auto status = next(token);
        if (status != SALLO_OK) return status;
    }
    return cancelled(cancellation) ? SALLO_CANCELLED : SALLO_OK;
}

SalloStatus sallo_run(SalloModel *model, const char *prompt, int32_t context,
                      int32_t budget, int32_t threads, SalloCancellation *cancellation,
                      SalloChunk chunk, void *user) {
    return sallo_run_diagnostic(model, prompt, context, budget, threads, cancellation, chunk, user, nullptr, 0);
}

SalloStatus sallo_run_diagnostic(SalloModel *model, const char *prompt, int32_t context,
                                 int32_t budget, int32_t threads, SalloCancellation *cancellation,
                                 SalloChunk chunk, void *user, char *diagnostic, size_t diagnostic_size) {
    ScopedLog log(diagnostic, diagnostic_size);
    if (!model || !prompt || !chunk || !cancellation || budget <= 0 || context <= budget) {
        return SALLO_ENGINE_ERROR;
    }
    if (cancelled(cancellation)) return SALLO_CANCELLED;

    const auto *vocab = llama_model_get_vocab(model->weights);
    const auto size = static_cast<int32_t>(std::char_traits<char>::length(prompt));
    const auto required = llama_tokenize(vocab, prompt, size, nullptr, 0, true, true);
    if (required >= 0) return SALLO_ENGINE_ERROR;
    if (required < -(context - budget)) return SALLO_CONTEXT_LIMIT;
    std::vector<llama_token> tokens(-required);
    if (llama_tokenize(vocab, prompt, size, tokens.data(), static_cast<int32_t>(tokens.size()), true, true) <= 0) {
        return SALLO_ENGINE_ERROR;
    }

    auto params = llama_context_default_params();
    params.n_ctx = context;
    params.n_batch = 128;
    params.n_ubatch = 128;
    params.n_threads = threads;
    params.n_threads_batch = threads;
    params.abort_callback = cancelled;
    params.abort_callback_data = cancellation;
    std::unique_ptr<llama_context, decltype(&llama_free)> ctx(
        llama_init_from_model(model->weights, params), llama_free);
    if (!ctx) return SALLO_CONTEXT_SETUP;

    std::unique_ptr<llama_batch_ext, decltype(&llama_batch_ext_free)> batch(
        llama_batch_ext_init(ctx.get()), llama_batch_ext_free);
    if (!batch) return SALLO_ALLOCATION_ERROR;

    llama_pos position = 0;
    auto decode = [&](const llama_token *input, size_t count, bool logits) {
        llama_batch_ext_clear(batch.get());
        for (size_t index = 0; index < count; ++index) {
            const auto row = llama_batch_ext_add_token(batch.get(), 0, input[index]);
            if (row < 0 || !llama_batch_ext_set_pos(batch.get(), row, &position)) return SALLO_ENGINE_ERROR;
            ++position;
        }
        if (logits && !llama_batch_ext_set_output_logits(batch.get(), static_cast<int32_t>(count - 1), true)) return SALLO_ENGINE_ERROR;
        if (llama_process(ctx.get(), LLAMA_PROCESS_TYPE_DECODE, batch.get()) != 0) {
            return cancelled(cancellation) ? SALLO_CANCELLED : SALLO_ENGINE_ERROR;
        }
        return SALLO_OK;
    };

    for (size_t offset = 0; offset < tokens.size(); offset += params.n_batch) {
        if (cancelled(cancellation)) return SALLO_CANCELLED;
        const auto count = std::min<size_t>(params.n_batch, tokens.size() - offset);
        const auto status = decode(tokens.data() + offset, count, offset + count == tokens.size());
        if (status != SALLO_OK) return status;
    }

    return generate(ctx.get(), vocab, budget, cancellation, chunk, user,
                    [&](llama_token token) { return decode(&token, 1, true); });
}

int32_t sallo_embedding_size(SalloModel *model) {
    return model ? llama_model_n_embd_out(model->weights) : 0;
}

SalloStatus sallo_embed(SalloModel *model, const char *text, float *output, int32_t count,
                        SalloCancellation *cancellation) {
    constexpr int32_t max_tokens = 512;
    if (!model || !text || !output || !cancellation || count < 1 || count != sallo_embedding_size(model)) {
        return SALLO_ENGINE_ERROR;
    }
    if (cancelled(cancellation)) return SALLO_CANCELLED;

    const auto *vocab = llama_model_get_vocab(model->weights);
    const auto size = static_cast<int32_t>(std::char_traits<char>::length(text));
    llama_token tokens[max_tokens];
    const auto n = llama_tokenize(vocab, text, size, tokens, max_tokens, true, false);
    if (n < 0) return SALLO_CONTEXT_LIMIT;
    if (n == 0) return SALLO_ENGINE_ERROR;

    auto params = llama_context_default_params();
    params.n_ctx = max_tokens;
    params.n_batch = max_tokens;
    params.n_ubatch = max_tokens;
    params.n_threads = 2;
    params.n_threads_batch = 2;
    params.pooling_type = LLAMA_POOLING_TYPE_MEAN;
    params.attention_type = LLAMA_ATTENTION_TYPE_NON_CAUSAL;
    params.embeddings = true;
    params.abort_callback = cancelled;
    params.abort_callback_data = cancellation;
    std::unique_ptr<llama_context, decltype(&llama_free)> ctx(
        llama_init_from_model(model->weights, params), llama_free);
    if (!ctx) return SALLO_ENGINE_ERROR;

    std::unique_ptr<llama_batch_ext, decltype(&llama_batch_ext_free)> batch(
        llama_batch_ext_init(ctx.get()), llama_batch_ext_free);
    if (!batch) return SALLO_ENGINE_ERROR;

    for (llama_pos i = 0; i < n; ++i) {
        auto row = llama_batch_ext_add_token(batch.get(), 0, tokens[i]);
        if (row < 0 || !llama_batch_ext_set_pos(batch.get(), row, &i) ||
            !llama_batch_ext_set_output_embd(batch.get(), row, true)) return SALLO_ENGINE_ERROR;
    }
    if (llama_process(ctx.get(), LLAMA_PROCESS_TYPE_DECODE, batch.get()) != 0) {
        return cancelled(cancellation) ? SALLO_CANCELLED : SALLO_ENGINE_ERROR;
    }
    const auto *features = llama_get_embeddings_seq(ctx.get(), 0);
    if (!features) return SALLO_ENGINE_ERROR;

    double norm = 0;
    for (int32_t i = 0; i < count; ++i) {
        norm += static_cast<double>(features[i]) * features[i];
    }
    if (!std::isfinite(norm) || norm <= 0) return SALLO_ENGINE_ERROR;
    const auto scale = static_cast<float>(1 / std::sqrt(norm));
    for (int32_t i = 0; i < count; ++i) output[i] = features[i] * scale;
    return cancelled(cancellation) ? SALLO_CANCELLED : SALLO_OK;
}

struct SalloVision {
    SalloModel *model;
    mtmd_context *projector;
};

SalloVision *sallo_vision_open(const char *weights, const char *projector, int32_t metal,
                               SalloCancellation *cancellation) {
    if (!projector || !cancellation || cancelled(cancellation)) return nullptr;
    std::unique_ptr<SalloModel, decltype(&sallo_close)> model(sallo_open(weights, metal, cancellation), sallo_close);
    if (!model) return nullptr;
    auto params = mtmd_context_params_default();
    params.use_gpu = metal != 0;
    params.n_threads = 2;
    params.warmup = false;
    params.print_timings = false;
    params.progress_callback = [](float, void *state) { return !cancelled(state); };
    params.progress_callback_user_data = cancellation;
    std::unique_ptr<mtmd_context, decltype(&mtmd_free)> image(
        mtmd_init_from_file(projector, model->weights, params), mtmd_free);
    if (!image || !mtmd_support_vision(image.get())) return nullptr;
    auto *result = new (std::nothrow) SalloVision{model.get(), image.get()};
    if (result) {
        model.release();
        image.release();
    }
    return result;
}

void sallo_vision_close(SalloVision *vision) {
    if (!vision) return;
    mtmd_free(vision->projector);
    sallo_close(vision->model);
    delete vision;
}

SalloStatus sallo_vision_caption(SalloVision *vision, const uint8_t *jpeg, size_t size,
                                  SalloCancellation *cancellation, SalloChunk chunk, void *user) {
    constexpr int context = 1536;
    constexpr int budget = 92;
    if (!vision || !jpeg || !chunk || !cancellation || size == 0) return SALLO_ENGINE_ERROR;
    if (cancelled(cancellation)) return SALLO_CANCELLED;
    auto entry = mtmd_helper_bitmap_init_from_buf(vision->projector, jpeg, size, false, mtmd_helper_init_opt_default());
    std::unique_ptr<mtmd_bitmap, decltype(&mtmd_bitmap_free)> bitmap(entry.bitmap, mtmd_bitmap_free);
    if (!bitmap) return SALLO_ENGINE_ERROR;

    const auto *model = vision->model->weights;
    auto message = std::string(mtmd_default_marker())
        + "\nDescribe what is visible in this image. Mention the scene, objects, colors and their positions. "
          "Use two short sentences in English. Describe visible details only.";
    const llama_chat_message messages[] = {{"user", message.c_str()}};
    const char *format = llama_model_chat_template(model, nullptr);
    char prompt[1600] = {};
    const auto length = llama_chat_apply_template(format, messages, 1, true, prompt, sizeof(prompt));
    if (length <= 0 || length >= static_cast<int>(sizeof(prompt))) return SALLO_ENGINE_ERROR;

    const mtmd_input_text text = {prompt, static_cast<size_t>(length), true, true};
    const mtmd_bitmap *images[] = {bitmap.get()};
    std::unique_ptr<mtmd_input_chunks, decltype(&mtmd_input_chunks_free)> parts(
        mtmd_input_chunks_init(), mtmd_input_chunks_free);
    if (!parts || mtmd_tokenize(vision->projector, parts.get(), &text, images, 1) != 0) return SALLO_ENGINE_ERROR;
    if (mtmd_helper_get_n_pos(parts.get()) + budget >= context) return SALLO_CONTEXT_LIMIT;

    auto params = llama_context_default_params();
    params.n_ctx = context;
    params.n_batch = 256;
    params.n_ubatch = 256;
    params.n_threads = 2;
    params.n_threads_batch = 2;
    params.abort_callback = cancelled;
    params.abort_callback_data = cancellation;
    std::unique_ptr<llama_context, decltype(&llama_free)> ctx(
        llama_init_from_model(vision->model->weights, params), llama_free);
    if (!ctx) return SALLO_ENGINE_ERROR;

    llama_pos position = 0;
    if (mtmd_helper_eval_chunks(vision->projector, ctx.get(), parts.get(), 0, 0, params.n_batch, true, &position) != 0) {
        return cancelled(cancellation) ? SALLO_CANCELLED : SALLO_ENGINE_ERROR;
    }
    std::unique_ptr<llama_batch_ext, decltype(&llama_batch_ext_free)> batch(
        llama_batch_ext_init(ctx.get()), llama_batch_ext_free);
    if (!batch) return SALLO_ENGINE_ERROR;
    return generate(ctx.get(), llama_model_get_vocab(model), budget, cancellation, chunk, user, [&](llama_token token) {
        llama_batch_ext_clear(batch.get());
        const auto row = llama_batch_ext_add_token(batch.get(), 0, token);
        if (row < 0 || !llama_batch_ext_set_pos(batch.get(), row, &position) ||
            !llama_batch_ext_set_output_logits(batch.get(), row, true)) return SALLO_ENGINE_ERROR;
        ++position;
        if (llama_process(ctx.get(), LLAMA_PROCESS_TYPE_DECODE, batch.get()) != 0) {
            return cancelled(cancellation) ? SALLO_CANCELLED : SALLO_ENGINE_ERROR;
        }
        return SALLO_OK;
    });
}

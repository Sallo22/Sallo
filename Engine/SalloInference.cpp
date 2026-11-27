#include "SalloInference.h"

#ifdef __APPLE__
#include <llama/llama.h>
#else
#include "llama.h"
#include "ggml-backend.h"
#endif

#include <algorithm>
#include <atomic>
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

SalloModel *sallo_open(const char *path, int32_t metal, SalloCancellation *cancellation) {
    if (!path || (cancellation && cancelled(cancellation))) return nullptr;
    static const bool initialized = [] {
        llama_backend_init();
#ifndef __APPLE__
        ggml_backend_load_all();
#endif
        return true;
    }();
    (void)initialized;
    auto params = llama_model_default_params();
    params.n_gpu_layers = metal ? 99 : 0;
    if (cancellation) {
        params.progress_callback = [](float, void *state) { return !cancelled(state); };
        params.progress_callback_user_data = cancellation;
    }
    auto *weights = llama_model_load_from_file(path, params);
    if (!weights) return nullptr;
    auto *model = new (std::nothrow) SalloModel{weights};
    if (!model) llama_model_free(weights);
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

void sallo_cancellation_free(SalloCancellation *cancellation) {
    delete cancellation;
}

SalloStatus sallo_run(SalloModel *model, const char *prompt, int32_t context,
                      int32_t budget, int32_t threads, SalloCancellation *cancellation,
                      SalloChunk chunk, void *user) {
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
    if (llama_tokenize(vocab, prompt, size, tokens.data(), tokens.size(), true, true) <= 0) {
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
    if (!ctx) return SALLO_ENGINE_ERROR;

    std::unique_ptr<llama_batch_ext, decltype(&llama_batch_ext_free)> batch(
        llama_batch_ext_init(ctx.get()), llama_batch_ext_free);
    if (!batch) return SALLO_ENGINE_ERROR;

    llama_pos position = 0;
    auto decode = [&](const llama_token *input, size_t count, bool logits) {
        llama_batch_ext_clear(batch.get());
        for (size_t index = 0; index < count; ++index) {
            const auto row = llama_batch_ext_add_token(batch.get(), 0, input[index]);
            if (row < 0 || !llama_batch_ext_set_pos(batch.get(), row, &position)) return SALLO_ENGINE_ERROR;
            ++position;
        }
        if (logits && !llama_batch_ext_set_output_logits(batch.get(), count - 1, true)) return SALLO_ENGINE_ERROR;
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

    std::unique_ptr<llama_sampler, decltype(&llama_sampler_free)> sampler(
        llama_sampler_chain_init(llama_sampler_chain_default_params()), llama_sampler_free);
    if (!sampler) return SALLO_ENGINE_ERROR;
    llama_sampler_chain_add(sampler.get(), llama_sampler_init_top_k(30));
    llama_sampler_chain_add(sampler.get(), llama_sampler_init_top_p(0.9f, 1));
    llama_sampler_chain_add(sampler.get(), llama_sampler_init_temp(0.55f));
    llama_sampler_chain_add(sampler.get(), llama_sampler_init_dist(LLAMA_DEFAULT_SEED));

    std::vector<char> piece(256);
    for (int32_t index = 0; index < budget; ++index) {
        if (cancelled(cancellation)) return SALLO_CANCELLED;
        auto token = llama_sampler_sample(sampler.get(), ctx.get(), -1);
        if (llama_vocab_is_eog(vocab, token)) break;
        auto length = llama_token_to_piece(vocab, token, piece.data(), piece.size(), 0, false);
        if (length < 0) {
            piece.resize(-length);
            length = llama_token_to_piece(vocab, token, piece.data(), piece.size(), 0, false);
        }
        if (length < 0) return SALLO_ENGINE_ERROR;
        if (length > 0) chunk(reinterpret_cast<const uint8_t *>(piece.data()), length, user);
        if (cancelled(cancellation)) return SALLO_CANCELLED;
        if (index + 1 == budget) break;
        const auto status = decode(&token, 1, true);
        if (status != SALLO_OK) return status;
    }
    return cancelled(cancellation) ? SALLO_CANCELLED : SALLO_OK;
}

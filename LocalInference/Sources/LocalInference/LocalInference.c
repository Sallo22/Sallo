#include "LocalInference.h"

#ifdef __APPLE__
#include <llama/llama.h>
#include <llama/ggml-backend.h>
#else
#include <llama.h>
#include <ggml-backend.h>
#endif

#include <pthread.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>

struct LadnoCancellation {
    atomic_bool stopped;
};

struct LadnoModel {
    struct llama_model *value;
};

static pthread_once_t backend_once = PTHREAD_ONCE_INIT;

static void initialize_backend(void) {
    ggml_backend_load_all();
    llama_backend_init();
}

LadnoCancellation *ladno_cancellation_create(void) {
    LadnoCancellation *result = malloc(sizeof(*result));
    if (result) atomic_init(&result->stopped, false);
    return result;
}

void ladno_cancellation_stop(LadnoCancellation *cancellation) {
    atomic_store(&cancellation->stopped, true);
}

void ladno_cancellation_free(LadnoCancellation *cancellation) {
    free(cancellation);
}

static bool is_cancelled(void *pointer) {
    return atomic_load(&((LadnoCancellation *)pointer)->stopped);
}

LadnoModel *ladno_model_open(const char *path) {
    pthread_once(&backend_once, initialize_backend);
    struct llama_model_params params = llama_model_default_params();
    params.n_gpu_layers = 0;
    params.use_mmap = true;
    struct llama_model *value = llama_model_load_from_file(path, params);
    if (!value) return NULL;
    LadnoModel *model = malloc(sizeof(*model));
    if (!model) {
        llama_model_free(value);
        return NULL;
    }
    model->value = value;
    return model;
}

void ladno_model_close(LadnoModel *model) {
    if (!model) return;
    llama_model_free(model->value);
    free(model);
}

int ladno_generate(const LadnoModel *model, const char *prompt, const char *grammar,
                   int max_tokens, int threads, LadnoCancellation *cancellation,
                   char *output, size_t capacity) {
    if (!model || !capacity || max_tokens < 1 || max_tokens > 192) return 2;
    output[0] = '\0';
    if (is_cancelled(cancellation)) return 1;

    const struct llama_vocab *vocab = llama_model_get_vocab(model->value);
    llama_token tokens[1024];
    int32_t count = llama_tokenize(vocab, prompt, (int32_t)strlen(prompt), tokens, 1024 - max_tokens, false, true);
    if (count <= 0) return 2;

    struct llama_context_params params = llama_context_default_params();
    params.n_ctx = 1024;
    params.n_batch = 128;
    params.n_ubatch = 128;
    params.n_threads = threads;
    params.n_threads_batch = threads;
    struct llama_context *context = llama_init_from_model(model->value, params);
    if (!context) return 2;
    llama_set_abort_callback(context, is_cancelled, cancellation);

    int result = 2;
    struct llama_sampler *sampler = llama_sampler_chain_init(llama_sampler_chain_default_params());
    struct llama_sampler *constraints = llama_sampler_init_grammar(vocab, grammar, "root");
    if (!constraints || !sampler) {
        llama_sampler_free(constraints);
        goto finish;
    }
    llama_sampler_chain_add(sampler, constraints);
    llama_sampler_chain_add(sampler, llama_sampler_init_greedy());

    for (int32_t offset = 0; offset < count; offset += 128) {
        int32_t length = count - offset < 128 ? count - offset : 128;
        if (llama_decode(context, llama_batch_get_one(tokens + offset, length)) != 0) goto finish;
    }

    size_t written = 0;
    for (int i = 0; i < max_tokens && !is_cancelled(cancellation); ++i) {
        llama_token token = llama_sampler_sample(sampler, context, -1);
        if (llama_vocab_is_eog(vocab, token)) {
            result = written > 0 ? 0 : 2;
            break;
        }
        int32_t bytes = llama_token_to_piece(vocab, token, output + written, (int32_t)(capacity - written - 1), 0, false);
        if (bytes < 0) goto finish;
        written += (size_t)bytes;
        output[written] = '\0';
        if (llama_decode(context, llama_batch_get_one(&token, 1)) != 0) goto finish;
    }

finish:
    llama_sampler_free(sampler);
    llama_free(context);
    return is_cancelled(cancellation) ? 1 : result;
}

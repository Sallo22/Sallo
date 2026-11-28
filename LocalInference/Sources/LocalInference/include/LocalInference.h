#ifndef LADNO_LOCAL_INFERENCE_H
#define LADNO_LOCAL_INFERENCE_H

#include <stddef.h>

typedef struct LadnoCancellation LadnoCancellation;
typedef struct LadnoModel LadnoModel;

LadnoCancellation *ladno_cancellation_create(void);
void ladno_cancellation_stop(LadnoCancellation *cancellation);
void ladno_cancellation_free(LadnoCancellation *cancellation);

LadnoModel *ladno_model_open(const char *path);
void ladno_model_close(LadnoModel *model);

// Returns 0 for a complete response, 1 for cancellation, 2 for inference failure.
int ladno_generate(const LadnoModel *model, const char *prompt, const char *grammar,
                   int max_tokens, int threads, LadnoCancellation *cancellation,
                   char *output, size_t capacity);

#endif

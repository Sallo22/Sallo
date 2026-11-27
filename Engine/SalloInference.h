#ifndef SALLO_INFERENCE_H
#define SALLO_INFERENCE_H
#include <stdint.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct SalloModel SalloModel;
typedef struct SalloVision SalloVision;
typedef struct SalloCancellation SalloCancellation;
typedef void (*SalloChunk)(const uint8_t *bytes, int32_t count, void *user);

typedef enum {
    SALLO_OK = 0,
    SALLO_CANCELLED,
    SALLO_CONTEXT_LIMIT,
    SALLO_ENGINE_ERROR,
    SALLO_CONTEXT_SETUP,
    SALLO_ALLOCATION_ERROR
} SalloStatus;

SalloModel *sallo_open(const char *path, int32_t metal, SalloCancellation *cancellation);
SalloModel *sallo_open_diagnostic(const char *path, int32_t metal, SalloCancellation *cancellation,
                                  char *diagnostic, size_t diagnostic_size);
void sallo_close(SalloModel *model);
int32_t sallo_embedding_size(SalloModel *model);
SalloStatus sallo_embed(SalloModel *model, const char *text, float *output, int32_t count,
                        SalloCancellation *cancellation);
SalloCancellation *sallo_cancellation_new(void);
void sallo_cancel(SalloCancellation *cancellation);
int32_t sallo_is_cancelled(SalloCancellation *cancellation);
void sallo_cancellation_free(SalloCancellation *cancellation);
SalloVision *sallo_vision_open(const char *weights, const char *projector, int32_t metal,
                               SalloCancellation *cancellation);
void sallo_vision_close(SalloVision *vision);
SalloStatus sallo_vision_caption(SalloVision *vision, const uint8_t *jpeg, size_t size,
                                  SalloCancellation *cancellation, SalloChunk chunk, void *user);

SalloStatus sallo_run(SalloModel *model, const char *prompt, int32_t context,
                      int32_t budget, int32_t threads, SalloCancellation *cancellation,
                      SalloChunk chunk, void *user);

SalloStatus sallo_run_diagnostic(SalloModel *model, const char *prompt, int32_t context,
                                 int32_t budget, int32_t threads, SalloCancellation *cancellation,
                                 SalloChunk chunk, void *user, char *diagnostic, size_t diagnostic_size);

#ifdef __cplusplus
}
#endif
#endif

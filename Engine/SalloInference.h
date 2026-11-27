#pragma once
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct SalloModel SalloModel;
typedef struct SalloCancellation SalloCancellation;
typedef void (*SalloChunk)(const uint8_t *bytes, int32_t count, void *user);

typedef enum {
    SALLO_OK = 0,
    SALLO_CANCELLED,
    SALLO_CONTEXT_LIMIT,
    SALLO_ENGINE_ERROR
} SalloStatus;

SalloModel *sallo_open(const char *path, int32_t metal, SalloCancellation *cancellation);
void sallo_close(SalloModel *model);
SalloCancellation *sallo_cancellation_new(void);
void sallo_cancel(SalloCancellation *cancellation);
void sallo_cancellation_free(SalloCancellation *cancellation);
SalloStatus sallo_run(SalloModel *model, const char *prompt, int32_t context,
                      int32_t budget, int32_t threads, SalloCancellation *cancellation,
                      SalloChunk chunk, void *user);

#ifdef __cplusplus
}
#endif

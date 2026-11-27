#include "SalloInference.h"
#include <cassert>
#include <iostream>
#include <string>

struct Output {
    std::string text;
    SalloCancellation *stop = nullptr;
};

static void collect(const uint8_t *bytes, int32_t count, void *state) {
    auto &output = *static_cast<Output *>(state);
    output.text.append(reinterpret_cast<const char *>(bytes), count);
    if (output.stop) sallo_cancel(output.stop);
}

int main(int argc, char **argv) {
    assert(argc == 2);
    auto *model = sallo_open(argv[1], 0, nullptr);
    assert(model);
    auto *stop = sallo_cancellation_new();
    assert(stop);
    const char *prompt =
        "<|im_start|>system\nAnswer in one short sentence.<|im_end|>\n"
        "<|im_start|>user\nWhat is the capital of France?<|im_end|>\n"
        "<|im_start|>assistant\n";
    Output answer;
    assert(sallo_run(model, prompt, 1024, 48, 2, stop, collect, &answer) == SALLO_OK);
    assert(answer.text.find("Paris") != std::string::npos);
    std::cout << answer.text << '\n';
    assert(sallo_run(model, prompt, 52, 48, 2, stop, collect, &answer) == SALLO_CONTEXT_LIMIT);
    Output interrupted{"", stop};
    assert(sallo_run(model, prompt, 1024, 48, 2, stop, collect, &interrupted) == SALLO_CANCELLED);
    assert(!interrupted.text.empty());
    sallo_cancellation_free(stop);
    sallo_close(model);
}

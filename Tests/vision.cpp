#include "SalloInference.h"
#include <cassert>
#include <fstream>
#include <iostream>
#include <iterator>
#include <string>
#include <vector>

static void append(const uint8_t *bytes, int32_t count, void *target) {
    static_cast<std::string *>(target)->append(reinterpret_cast<const char *>(bytes), count);
}

int main(int argc, char **argv) {
    assert(argc == 4);
    std::ifstream source(argv[3], std::ios::binary);
    std::vector<uint8_t> image{std::istreambuf_iterator<char>(source), {}};
    assert(!image.empty());

    auto *cancel = sallo_cancellation_new();
    auto *vision = sallo_vision_open(argv[1], argv[2], 0, cancel);
    assert(vision);
    std::string caption;
    assert(sallo_vision_caption(vision, image.data(), image.size(), cancel, append, &caption) == SALLO_OK);
    assert(caption.find("plate") != std::string::npos || caption.find("table") != std::string::npos);
    std::cout << caption << '\n';
    sallo_cancel(cancel);
    assert(sallo_vision_caption(vision, image.data(), image.size(), cancel, append, &caption) == SALLO_CANCELLED);
    sallo_vision_close(vision);
    sallo_cancellation_free(cancel);
}

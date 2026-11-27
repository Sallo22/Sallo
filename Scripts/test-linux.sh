#!/usr/bin/env bash
set -euo pipefail

if [[ "$#" -lt 3 ]]; then
    echo 'Usage: test-linux.sh <llama.cpp b12816 source> <b12816 Linux binaries> <Flick GGUF> [Moss GGUF] [Flint GGUF]' >&2
    exit 1
fi

source_tree="$(realpath "$1")"
binaries="$(realpath "$2")"
shift 2
models=()
for path in "$@"; do models+=("$(realpath "$path")"); done
swiftc="${SWIFTC:-swiftc}"

cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
export GGML_BACKEND_PATH="$binaries/libggml-cpu-x64.so"

g++ -std=c++17 -O2 -Wall -Wextra -IEngine -I"$source_tree/include" -I"$source_tree/ggml/include" -I"$source_tree/tools/mtmd" \
    -c Engine/SalloInference.cpp -o "$work/engine.o"
g++ -std=c++17 -O2 -Wall -Wextra -IEngine Tests/inference.cpp "$work/engine.o" \
    -L"$binaries" -Wl,-rpath,"$binaries" -lllama -lggml -lmtmd -o "$work/inference-test"

for model in "${models[@]}"; do
    if ! "$work/inference-test" "$model" 2>"$work/inference.log"; then
        cat "$work/inference.log" >&2
        exit 1
    fi
done

"$swiftc" -frontend -parse App/*.swift
"$swiftc" -import-objc-header Engine/SalloInference.h -L "$binaries" -Xlinker -rpath -Xlinker "$binaries" \
    -lllama -lggml -lmtmd -lstdc++ App/Domain.swift App/Inference.swift App/Orchestrator.swift App/WorkspaceStore.swift \
    App/Skills.swift App/MotionRecipe.swift App/SemanticIndex.swift \
    Tests/CoreSmoke.swift Tests/LinuxDeviceAdapter.swift "$work/engine.o" -o "$work/core-test"
if ! "$work/core-test" "${models[0]}" 2>"$work/core.log"; then
    cat "$work/core.log" >&2
    exit 1
fi


if [[ -n "${SALLO_VISION_WEIGHTS:-}" && -n "${SALLO_VISION_PROJECTOR:-}" && -n "${SALLO_VISION_JPEG:-}" ]]; then
    g++ -std=c++17 -O2 -Wall -Wextra -IEngine Tests/vision.cpp "$work/engine.o" \
        -L"$binaries" -Wl,-rpath,"$binaries" -lmtmd -lllama -lggml -o "$work/vision-test"
    if ! "$work/vision-test" "$SALLO_VISION_WEIGHTS" "$SALLO_VISION_PROJECTOR" "$SALLO_VISION_JPEG" 2>"$work/vision.log"; then
        tail -80 "$work/vision.log" >&2
        exit 1
    fi
fi

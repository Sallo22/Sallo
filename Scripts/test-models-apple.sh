#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
frameworks="$root/Vendor/llama.xcframework/macos-arm64_x86_64"
test -r "$frameworks/llama.framework/llama"
work="$(mktemp -d)"
server_pid=""
cleanup() {
    if [[ -n "$server_pid" ]]; then kill "$server_pid" 2>/dev/null || true; fi
    /bin/rm -r "$work"
}
trap cleanup EXIT

xcrun clang++ -std=c++17 -O2 -F "$frameworks" -c Engine/SalloInference.cpp -o "$work/engine.o"
xcrun swiftc -swift-version 5 -F "$frameworks" -framework llama \
    -Xlinker -rpath -Xlinker "$frameworks" -lc++ -import-objc-header Engine/SalloInference.h \
    App/Domain.swift App/Skills.swift App/Models.swift App/Inference.swift Tests/ModelLifecycle.swift \
    "$work/engine.o" -o "$work/model-lifecycle"

url="$("$work/model-lifecycle" --model-url)"
curl -fLsS --retry 3 --max-time 240 -o "$work/compact.gguf" "$url"
python3 - "$work" <<'PY' >"$work/http.log" 2>&1 &
import functools
import http.server
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=root)
with http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
    (root / "port").write_text(str(server.server_port))
    server.serve_forever()
PY
server_pid=$!
for attempt in {1..100}; do
    [[ -s "$work/port" ]] && break
    sleep 0.1
done
port="$(cat "$work/port")"
if ! "$work/model-lifecycle" "$work/compact.gguf" "http://127.0.0.1:$port/compact.gguf" >"$work/test.log" 2>&1; then
    tail -100 "$work/test.log"
    cat "$work/http.log"
    exit 1
fi
tail -1 "$work/test.log"

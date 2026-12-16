# Tested with Wasmtime 51.0.1 for WASI 0.3.3.
run target=("debug"): (build target)
    wasmtime run -S http=y -S p3=y _build/cli.wasm

test: build
    wasm-tools validate --features all _build/cli.wasm
    wasmtime run -S http=y -S p3=y _build/cli.wasm > _build/greetings.txt
    sort _build/greetings.txt > _build/sorted.txt
    printf 'GET https://example.invalid/hello\nHello, World!\nHello, Wow!\n' | diff - _build/sorted.txt

build target=("debug"):
    @echo 'Building targeting {{ target }}'
    moon build --target wasm --{{ target }} example/gen
    wasm-tools component embed --encoding utf16 wit _build/wasm/{{ target }}/build/moonbit-community/async_wasi_cli/example/gen/gen.wasm -o _build/cli.core.wasm
    wasm-tools component new _build/cli.core.wasm -o _build/cli.wasm

fetch:
    wkg fetch -t wit

# wkg 0.16.3 update panics after writing the lock. Resolve without a prior lock.
update:
    mkdir -p _build
    dir=$(mktemp -d _build/wkg-update.XXXXXX) && (cd "$dir" && wkg fetch -t wit ../../wit) && cp "$dir/wkg.lock" wkg.lock

generate: fetch
    wit-bindgen moonbit --project-name moonbit-community/async_wasi_cli --gen-dir example/gen --ignore-module-file --ignore-stub wit
    moon fmt
    moon check --target wasm

clean:
    @echo 'Cleaning project'
    moon clean

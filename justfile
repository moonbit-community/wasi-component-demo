run target=("debug"): (build target)
    wasmtime run -S http=y -S p3=y -W component-model=y -W component-model-async=y _build/cli.wasm

build target=("debug"):
    @echo 'Building targeting {{ target }}'
    moon build --target wasm --{{ target }}
    wasm-tools component embed --encoding utf16 wit _build/wasm/{{ target }}/build/gen/gen.wasm -o _build/cli.core.wasm
    wasm-tools component new _build/cli.core.wasm -o _build/cli.wasm

generate:
    wit-bindgen moonbit --project-name moonbit-community/async_wasi_cli --ignore-module-file --ignore-stub wit
    moon fmt
    moon check --target wasm

clean:
    @echo 'Cleaning project'
    moon clean

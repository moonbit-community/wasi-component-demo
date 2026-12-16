# Async WASI CLI

The root MoonBit module provides WASI 0.3.3 bindings. The `example` workspace member uses them to print two concurrent greetings, then builds and inspects `GET https://example.invalid/hello` with `wasi:http/types`. It never sends the request.

With MoonBit, just, wasm-tools and Wasmtime 51.0.1 on `PATH`, run from the repository root:

```sh
just run   # build and run the example
just test  # validate the component and check all three output lines
```

WIT dependencies are vendored. To regenerate bindings, use `just generate` with wkg 0.16.3 and wit-bindgen 0.64.1. `just fetch` restores locked dependencies; `just update` resolves them afresh.

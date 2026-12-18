//x:build js && wasm

module api

import fmt

export function (self_recv: &InternalContext).serve(_: ServeOptions) -> (ServeResult, Error) {
    return (ServeResult {}, fmt::errorf("The \"serve\" API is not supported when using WebAssembly"))
}

struct ApiHandler {
}

function (self_recv: &ApiHandler).broadcast_build_result(_: BuildResult, _: BuildSummary) {
}

function (self_recv: &ApiHandler).stop() {
}

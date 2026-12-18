// Copyright 2018, OpenCensus Authors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

//x:build go1.9

module tag

import context
import runtime.pprof

function do_1(ctx: context::Context, f: (ctx: context::Context) -> unit) {
    let m = from_context(ctx)
    let mutable keyvals = ([string])::with_capacity(2 * m.m.length())
    for (k, v) in m.m {
        keyvals = keyvals.appending_all([k.name(), v.value])
    }
    pprof::do(ctx, pprof::labels(keyvals...), f)
}

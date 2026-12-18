// Copyright 2017, OpenCensus Authors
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

module trace

import encoding.binary

const DEFAULT_SAMPLING_PROBABILITY = 1e-4

// Sampler decides whether a trace should be sampled and exported.
export type Sampler = (SamplingParameters) -> SamplingDecision

// SamplingParameters contains the values passed to a Sampler.
export struct SamplingParameters {
    export parent_context: SpanContext `json:"ParentContext" xml:"ParentContext,xdefault"`,
    export trace_id: TraceID `json:"TraceID" xml:"TraceID,xdefault"`,
    export span_id: SpanID `json:"SpanID" xml:"SpanID,xdefault"`,
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export has_remote_parent: boolean `json:"HasRemoteParent" xml:"HasRemoteParent,xdefault"`,
}

// SamplingDecision is the value returned by a Sampler.
export struct SamplingDecision {
    export sample: boolean `json:"Sample" xml:"Sample,xdefault"`,
}

// ProbabilitySampler returns a Sampler that samples a given fraction of traces.
//
// It also samples spans whose parents are sampled.
export function probability_sampler(mutable fraction: float) -> Sampler {
    if not (fraction >= 0) {
        fraction = 0
    } else if fraction >= 1 {
        return always_sample()
    }
    let trace_id_upper_bound = ((fraction * (1 << 63)) as uint64)
    return (function(p: SamplingParameters) -> SamplingDecision {
        if p.parent_context.is_sampled() {
            return SamplingDecision { sample: true }
        }
        let x = binary::big_endian.uint64(p.trace_id[0..<8]) >> 1
        return SamplingDecision { sample: x < trace_id_upper_bound }
    } as Sampler)
}

// AlwaysSample returns a Sampler that samples every trace.
// Be careful about using this sampler in a production application with
// significant traffic: a new trace will be started and exported for every
// request.
export function always_sample() -> Sampler {
    return function(p: SamplingParameters) -> SamplingDecision {
        return SamplingDecision { sample: true }
    }
}

// NeverSample returns a Sampler that samples no traces.
export function never_sample() -> Sampler {
    return function(p: SamplingParameters) -> SamplingDecision {
        return SamplingDecision { sample: false }
    }
}

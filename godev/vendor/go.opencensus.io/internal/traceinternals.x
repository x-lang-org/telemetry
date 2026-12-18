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

module internal

import time

// Trace allows internal access to some trace functionality.
// TODO(#412): remove this
export let mutable trace: any

// LocalSpanStoreEnabled true if the local span store is enabled.
export let mutable local_span_store_enabled: boolean

// BucketConfiguration stores the number of samples to store for span buckets
// for successful and failed spans for a particular span name.
export struct BucketConfiguration {
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export max_requests_succeeded: integer `json:"MaxRequestsSucceeded" xml:"MaxRequestsSucceeded,xdefault"`,
    export max_requests_errors: integer `json:"MaxRequestsErrors" xml:"MaxRequestsErrors,xdefault"`,
}

// PerMethodSummary is a summary of the spans stored for a single span name.
export struct PerMethodSummary {
    export active: integer `json:"Active" xml:"Active,xdefault"`,
    export latency_buckets: [LatencyBucketSummary] `json:"LatencyBuckets" xml:"LatencyBuckets,xdefault"`,
    export error_buckets: [ErrorBucketSummary] `json:"ErrorBuckets" xml:"ErrorBuckets,xdefault"`,
}

// LatencyBucketSummary is a summary of a latency bucket.
export struct LatencyBucketSummary {
    export min_latency: time::Duration `json:"MinLatency" xml:"MinLatency,xdefault"`,
    export max_latency: time::Duration `json:"MaxLatency" xml:"MaxLatency,xdefault"`,
    export size: integer `json:"Size" xml:"Size,xdefault"`,
}

// ErrorBucketSummary is a summary of an error bucket.
export struct ErrorBucketSummary {
    export error_code: int32 `json:"ErrorCode" xml:"ErrorCode,xdefault"`,
    export size: integer `json:"Size" xml:"Size,xdefault"`,
}

// Copyright 2019, OpenCensus Authors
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
//

module tag

// valueTTLNoPropagation prevents tag from propagating.
const VALUE_TTL_NO_PROPAGATION = 0
// valueTTLUnlimitedPropagation allows tag to propagate without any limits on number of hops.
const VALUE_TTL_UNLIMITED_PROPAGATION = -1

// TTL is metadata that specifies number of hops a tag can propagate.
// Details about TTL metadata is specified at https://github.com/census-instrumentation/opencensus-specs/blob/master/tags/TagMap.md#tagmetadata
export struct TTL {
    ttl: integer,
}

// TTLUnlimitedPropagation is TTL metadata that allows tag to propagate without any limits on number of hops.
export let ttl_unlimited_propagation = TTL { ttl: VALUE_TTL_UNLIMITED_PROPAGATION }
// TTLNoPropagation is TTL metadata that prevents tag from propagating.
export let ttl_no_propagation = TTL { ttl: VALUE_TTL_NO_PROPAGATION }

struct Metadatas {
    ttl: TTL,
}

// Metadata applies metadatas specified by the function.
export type Metadata = (&Metadatas) -> unit

// WithTTL applies metadata with provided ttl.
export function with_ttl(ttl: TTL) -> Metadata {
    return function(mutable m: &Metadatas) {
        m.ttl = ttl
    }
}

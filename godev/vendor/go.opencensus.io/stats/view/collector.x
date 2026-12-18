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
//

module view

import sort
import time
import "go.opencensus.io/internal/tagencoding"
import "go.opencensus.io/tag"

struct Collector {
    signatures: {string: AggregationData},
    a: &Aggregation,
}

function (mutable c: &Collector).add_sample(s: string, v: float, attachments: {string: any}, t: time::Time) {
    let (mutable aggregator, ok) = c.signatures[s]
    if not ok {
        aggregator = c.a.new_data(t)
        c.signatures[s] = aggregator
    }
    aggregator.add_sample(v, attachments, t)
}

// collectRows returns a snapshot of the collected Row values.
function (c: &Collector).collected_rows(keys: [tag::Key]) -> [&Row] {
    let mutable rows = ([&Row])::with_capacity(c.signatures.length())
    for (sig, aggregator) in c.signatures {
        let tags = decode_tags((sig as [byte]), keys)
        let row = &Row { tags: tags, data: aggregator.clone() }
        rows = rows.appending(row)
    }
    return rows
}

function (mutable c: &Collector).clear_rows() {
    c.signatures = ({string: AggregationData})::new()
}

// encodeWithKeys encodes the map by using values
// only associated with the keys provided.
function encode_with_keys(m: &tag::Map, keys: [tag::Key]) -> [byte] {
    let mutable req_len = 0
    for k in keys {
        let (s, _) = m.value(k)
        req_len += s.length() + 1
    }
    let vb = &tagencoding::Values { buffer: ([byte])::with_length(req_len) }
    for k_1 in keys {
        let (v, _) = m.value(k_1)
        vb.write_value((v as [byte]))
    }
    return vb.bytes()
}

// decodeTags decodes tags from the buffer and
// orders them by the keys.
function decode_tags(buf: [byte], keys: [tag::Key]) -> [tag::Tag] {
    let mutable vb = &tagencoding::Values { buffer: buf }
    let mutable tags: [tag::Tag] = nil
    for k in keys {
        let v = vb.read_value()
        if v != nil {
            tags = tags.appending(tag::Tag { key: k, value: (v as string) })
        }
    }
    vb.read_index = 0
    sort::slice(tags, function(i: integer, j: integer) -> boolean {
        return tags[i].key.name() < tags[j].key.name()
    })
    return tags
}

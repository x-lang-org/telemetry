/*
 *
 * Copyright 2020 gRPC authors.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

module credentials

import crypto.tls

const ALPN_PROTO_STR_H2 = "h2"

// AppendH2ToNextProtos appends h2 to next protos.
export function append_h2_to_next_protos(ps: [string]) -> [string] {
    for p in ps {
        if p == ALPN_PROTO_STR_H2 {
            return ps
        }
    }
    let mutable ret = ([string])::with_capacity(ps.length() + 1)
    ret = ret.extend(ps)
    return ret.appending(ALPN_PROTO_STR_H2)
}

// CloneTLSConfig returns a shallow clone of the exported
// fields of cfg, ignoring the unexported sync.Once, which
// contains a mutex and must not be copied.
//
// If cfg is nil, a new zero tls.Config is returned.
//
// TODO: inline this function if possible.
export function clone_tls_config(cfg: &tls::Config) -> &tls::Config {
    if cfg == nil {
        return &tls::Config {}
    }
    return cfg.clone()
}

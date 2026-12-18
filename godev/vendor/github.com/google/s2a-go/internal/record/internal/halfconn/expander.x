/*
 *
 * Copyright 2021 Google LLC
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     https://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

module halfconn

import fmt
import hash
import "golang.org/x/crypto/hkdf"

// hkdfExpander is the interface for the HKDF expansion function; see
// https://tools.ietf.org/html/rfc5869 for details. its use in TLS 1.3 is
// specified in https://tools.ietf.org/html/rfc8446#section-7.2
interface HkdfExpander {
    private function expand(secret: [byte], label_: [byte], length: integer) -> ([byte], Error)
}

// defaultHKDFExpander is the default HKDF expander which uses Go's crypto/hkdf
// for HKDF expansion.
struct DefaultHKDFExpander {
    h: () -> hash::Hash,
}

// newDefaultHKDFExpander creates an instance of the default HKDF expander
// using the given hash function.
function new_default_hkdf_expander(h: () -> hash::Hash) -> HkdfExpander {
    return &DefaultHKDFExpander { h: h }
}

function (d: &DefaultHKDFExpander).expand(secret: [byte], label_: [byte], length: integer) -> ([byte], Error) {
    let out_buf = ([byte])::with_length(length)
    let (n, err) = hkdf::expand(d.h, secret, label_).read(out_buf)
    if err != nil {
        return (nil, fmt::errorf("hkdf.Expand.Read failed with error: %v", err))
    }
    if n < length {
        return (nil, fmt::errorf("hkdf.Expand.Read returned unexpected length, got %d, want %d", n, length))
    }
    return (out_buf, nil)
}

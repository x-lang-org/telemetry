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

// Package credentials defines APIs for parsing SPIFFE ID.
//
// All APIs in this package are experimental.

module credentials

import crypto.tls
import crypto.x509
import net.url
import "google.golang.org/grpc/grpclog"

let logger = grpclog::component("credentials")

// SPIFFEIDFromState parses the SPIFFE ID from State. If the SPIFFE ID format
// is invalid, return nil with warning.
export function spiffeid_from_state(state: tls::ConnectionState) -> &url::URL {
    if (state.peer_certificates.length() == 0) or (state.peer_certificates[0].ur_is.length() == 0) {
        return nil
    }
    return spiffeid_from_cert(state.peer_certificates[0])
}

// SPIFFEIDFromCert parses the SPIFFE ID from x509.Certificate. If the SPIFFE
// ID format is invalid, return nil with warning.
export function spiffeid_from_cert(cert: &x509::Certificate) -> &url::URL {
    if (cert == nil) or (cert.ur_is == nil) {
        return nil
    }
    let mutable spiffe_id: &url::URL = nil
    for uri in cert.ur_is {
        if (uri == nil) or (uri.scheme != "spiffe") or (uri.opaque != "") or ((uri.user != nil) and (uri.user.username() != "")) {
            continue
        }
        if uri.string().length() > 2048 {
            logger.warning("invalid SPIFFE ID: total ID length larger than 2048 bytes")
            return nil
        }
        if (uri.host.length() == 0) or (uri.path.length() == 0) {
            logger.warning("invalid SPIFFE ID: domain or workload ID is empty")
            return nil
        }
        if uri.host.length() > 255 {
            logger.warning("invalid SPIFFE ID: domain length larger than 255 characters")
            return nil
        }
        if cert.ur_is.length() > 1 {
            logger.warning("invalid SPIFFE ID: multiple URI SANs")
            return nil
        }
        spiffe_id = uri
    }
    return spiffe_id
}

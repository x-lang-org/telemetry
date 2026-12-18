/*
 *
 * Copyright 2026 gRPC authors.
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

module google

import context
import encoding.base64
import encoding.json
import fmt
import io
import net
import net.http
import net.url
import os
import strings
import time
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/internal/transport"
import "google.golang.org/grpc/status"

// The HTTP transport timeout values match newDefaultHTTPClient in the
// GCE metadata client package (cloud.google.com/go/compute/metadata):
//
// Proxy is nil to bypass environment proxies per gRFC A83, a 2s dial
// timeout fails fast if the local metadata server is unreachable, TCP
// keep-alive is set to 30s, and idle pooled connections close after 60s.
let default_metadata_http_client = &http::Client { transport: &http::Transport { proxy: nil, dial_context: (&net::Dialer { timeout: 2 * time::SECOND, keep_alive: 30 * time::SECOND }).dial_context, idle_conn_timeout: 60 * time::SECOND } }

// idTokenFetcher fetches ID tokens from the GCE Metadata Server.
struct IdTokenFetcher {
    client: &http::Client,
    metadata_host: string,
}

// newIDTokenFetcher creates a new idTokenFetcher configured to send direct,
// unproxied HTTP requests to the GCE metadata server.
function new_id_token_fetcher() -> &IdTokenFetcher {
    let mutable host = os::getenv("GCE_METADATA_HOST")
    if host == "" {
        host = "metadata.google.internal"
    }
    return &IdTokenFetcher { metadata_host: host, client: default_metadata_http_client }
}

// fetchIDToken fetches an ID token for the given audience from the GCE
// Metadata Server.
//
// It takes a context controlling HTTP request cancellation and an audience
// string for the requested token. It returns the raw JWT token string,
// expiration timestamp parsed from the token's "exp" claim, and an error
// mapped to a gRPC status if the HTTP request or JWT parsing fails:
//   - If the HTTP request fails with a status that maps to gRPC UNAVAILABLE
//     according to HTTP to gRPC status code mappings, it returns UNAVAILABLE.
//   - All other HTTP error status codes and JWT parsing failures map to
//     UNAUTHENTICATED.
//   - Non-HTTP request failures are mapped to UNAVAILABLE.
function (f: &IdTokenFetcher).fetch_id_token(ctx: context::Context, audience: string) -> (string, time::Time, Error) {
    let req_url = fmt::sprintf("http://%s/computeMetadata/v1/instance/service-accounts/default/identity?audience=%s&format=full", f.metadata_host, url::query_escape(audience))
    let (req, mutable err) = http::new_request_with_context(ctx, http::METHOD_GET, req_url, nil)
    if err != nil {
        return ("", time::Time {}, status::errorf(codes::UNAVAILABLE, "credentials: failed to fetch ID token: %v", err))
    }
    req.header.set("Metadata-Flavor", "Google")
    let (resp, _tmp) = f.client.do(req)
    err = _tmp
    if err != nil {
        return ("", time::Time {}, status::errorf(codes::UNAVAILABLE, "credentials: failed to fetch ID token: %v", err))
    }
    defer resp.body.close()
    let (body, _tmp_1) = io::read_all(io::limit_reader(resp.body, 1 << 20))
    err = _tmp_1
    if err != nil {
        return ("", time::Time {}, status::errorf(codes::UNAVAILABLE, "credentials: failed to fetch ID token: %v", err))
    }
    if resp.status_code != http::STATUS_OK {
        when transport::http_status_conv_tab[resp.status_code] is {
            codes::UNAVAILABLE => {
                return ("", time::Time {}, status::errorf(codes::UNAVAILABLE, "credentials: failed to fetch ID token: HTTP status %d: %s", resp.status_code, strings::trim_space((body as string))))
            }
            _ => {
                return ("", time::Time {}, status::errorf(codes::UNAUTHENTICATED, "credentials: failed to fetch ID token: HTTP status %d: %s", resp.status_code, strings::trim_space((body as string))))
            }
        }
    }
    let raw_jwt = strings::trim_space((body as string))
    let (expiry, _tmp_2) = parse_jwt_expiry(raw_jwt)
    err = _tmp_2
    if err != nil {
        return ("", time::Time {}, status::errorf(codes::UNAUTHENTICATED, "credentials: failed to fetch ID token: %v", err))
    }
    return (raw_jwt, expiry, nil)
}

struct JwtPayload {
    export exp: float `json:"exp" xml:"Exp,xdefault"`,
}

// parseJWTExpiry parses a JWT string to extract its expiration timestamp
// ("exp" claim).
//
// A compact JWT consists of three dot-separated, Base64URL-encoded parts:
//  1. Header: Contains metadata like algorithm and token type. Ignored here.
//  2. Payload: Contains token claims in JSON format. Decoded to extract the
//     expiration timestamp ("exp").
//  3. Signature: Cryptographic signature. Ignored here.
//
// Per gRFC A83, if the JWT format is invalid or the "exp" claim cannot be
// extracted, an error is returned.
function parse_jwt_expiry(jwt_str: string) -> (time::Time, Error) {
    let parts = strings::split(jwt_str, ".")
    if parts.length() != 3 {
        return (time::Time {}, fmt::errorf("invalid JWT format: expected 3 parts, got %d", parts.length()))
    }
    let (data, err) = base64::raw_url_encoding.decode_string(parts[1])
    if err != nil {
        return (time::Time {}, fmt::errorf("failed to decode JWT payload: %v", err))
    }
    let payload: JwtPayload = JwtPayload {}
    {
        let err_1 = json::unmarshal(data, &payload)
        if err_1 != nil {
            return (time::Time {}, fmt::errorf("failed to unmarshal JWT payload: %v", err_1))
        }
    }
    if payload.exp <= 0 {
        return (time::Time {}, fmt::errorf("missing or invalid 'exp' claim in JWT payload"))
    }
    return (time::unix((payload.exp as int64), 0), nil)
}

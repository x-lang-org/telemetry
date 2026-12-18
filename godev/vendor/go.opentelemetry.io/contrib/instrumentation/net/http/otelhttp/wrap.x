// Copyright The OpenTelemetry Authors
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

module otelhttp

import context
import io
import net.http
import "go.opentelemetry.io/otel/propagation"

let _: io::ReadCloser = &BodyWrapper {}

// bodyWrapper wraps a http.Request.Body (an io.ReadCloser) to track the number
// of bytes read and the last error.
struct BodyWrapper {
    export io::ReadCloser,
    record: (n: int64) -> unit,
    read_field: int64,
    err: Error,
}

export function (mutable w: &BodyWrapper).read(b: [byte]) -> (integer, Error) {
    let (n, err) = w.ReadCloser.read(b)
    let n1 = (n as int64)
    w.read_field += n1
    w.err = err
    w.record(n1)
    return (n, err)
}

export function (w: &BodyWrapper).close() -> Error {
    return w.ReadCloser.close()
}

let _: http::ResponseWriter = &RespWriterWrapper {}

// respWriterWrapper wraps a http.ResponseWriter in order to track the number of
// bytes written, the last error, and to catch the first written statusCode.
// TODO: The wrapped http.ResponseWriter doesn't implement any of the optional
// types (http.Hijacker, http.Pusher, http.CloseNotifier, http.Flusher, etc)
// that may be useful when using it in real life situations.
struct RespWriterWrapper {
    export ResponseWriter: http::ResponseWriter,
    record: (n: int64) -> unit,
    ctx: context::Context,
    props: propagation::TextMapPropagator,
    written: int64,
    status_code: integer,
    err: Error,
    wrote_header: boolean,
}

export function (w: &RespWriterWrapper).header() -> http::Header {
    return w.ResponseWriter.header()
}

export function (mutable w: &RespWriterWrapper).write(p: [byte]) -> (integer, Error) {
    if not w.wrote_header {
        w.write_header(http::STATUS_OK)
    }
    let (n, err) = w.ResponseWriter.write(p)
    let n1 = (n as int64)
    w.record(n1)
    w.written += n1
    w.err = err
    return (n, err)
}

// WriteHeader persists initial statusCode for span attribution.
// All calls to WriteHeader will be propagated to the underlying ResponseWriter
// and will persist the statusCode from the first call.
// Blocking consecutive calls to WriteHeader alters expected behavior and will
// remove warning logs from net/http where developers will notice incorrect handler implementations.
export function (mutable w: &RespWriterWrapper).write_header(status_code: integer) {
    if not w.wrote_header {
        w.wrote_header = true
        w.status_code = status_code
    }
    w.ResponseWriter.write_header(status_code)
}

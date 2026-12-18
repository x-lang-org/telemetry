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

module ochttp

import context
import io
import net.http
import strconv
import sync
import time
import "go.opencensus.io/stats"
import "go.opencensus.io/tag"

// statsTransport is an http.RoundTripper that collects stats for the outgoing requests.
struct StatsTransport {
    base: http::RoundTripper,
}

// RoundTrip implements http.RoundTripper, delegating to Base and recording stats for the request.
export function (t: StatsTransport).round_trip(mutable req: &http::Request) -> (&http::Response, Error) {
    let (ctx, _) = tag::new(req.context(), tag::upsert(key_client_host, req.host), tag::upsert(host, req.host), tag::upsert(key_client_path, req.url.path), tag::upsert(path, req.url.path), tag::upsert(key_client_method, req.method), tag::upsert(method, req.method))
    req = req.with_context(ctx)
    let mutable track = &Tracker { start: time::now(), ctx: ctx }
    if req.body == nil {
        track.req_size = -1
    } else if req.content_length > 0 {
        track.req_size = req.content_length
    }
    stats::record(ctx, client_request_count.m(1))
    let (mutable resp, err) = t.base.round_trip(req)
    if err != nil {
        track.status_code = http::STATUS_INTERNAL_SERVER_ERROR
        track.end()
    } else {
        track.status_code = resp.status_code
        if req.method != "HEAD" {
            track.resp_content_length = resp.content_length
        }
        if resp.body == nil {
            track.end()
        } else {
            track.body = resp.body
            resp.body = wrapped_body(track, resp.body)
        }
    }
    return (resp, err)
}

// CancelRequest cancels an in-flight request by closing its connection.
export function (t: StatsTransport).cancel_request(req: &http::Request) {
    interface Canceler {
        function cancel_request(&http::Request)
    }
    {
        let (cr, ok) = try_as<Canceler>(t.base)
        if ok {
            cr.cancel_request(req)
        }
    }
}

struct Tracker {
    ctx: context::Context,
    resp_size: int64,
    resp_content_length: int64,
    req_size: int64,
    start: time::Time,
    body: io::ReadCloser,
    status_code: integer,
    end_once: sync::Once,
}

let _: io::ReadCloser = (nil as (&Tracker))

function (t: &Tracker).end() {
    t.end_once.do(function() {
        let latency_ms = (time::since(t.start) as float) / (time::MILLISECOND as float)
        let mutable resp_size = t.resp_size
        if (t.resp_size == 0) and (t.resp_content_length > 0) {
            resp_size = t.resp_content_length
        }
        let mutable m = ([stats::Measurement]) { client_sent_bytes.m(t.req_size), client_received_bytes.m(resp_size), client_roundtrip_latency.m(latency_ms), client_latency.m(latency_ms), client_response_bytes.m(t.resp_size) }
        if t.req_size >= 0 {
            m = m.appending(client_request_bytes.m(t.req_size))
        }
        stats::record_with_tags(t.ctx, ([tag::Mutator]) { tag::upsert(status_code, strconv::itoa(t.status_code)), tag::upsert(key_client_status, strconv::itoa(t.status_code)) }, m...)
    })
}

export function (mutable t: &Tracker).read(b: [byte]) -> (integer, Error) {
    let (n, err) = t.body.read(b)
    t.resp_size += (n as int64)
    when err is {
        nil => {
            return (n, nil)
        }
        io::eof => {
            t.end()
        }
    }
    return (n, err)
}

export function (t: &Tracker).close() -> Error {
    t.end()
    return t.body.close()
}

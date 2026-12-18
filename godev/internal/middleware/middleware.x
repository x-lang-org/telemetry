// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package middleware implements a simple middleware pattern for http handlers,
// along with implementations for some common middlewares.

module middleware

import fmt
import net.http
import runtime.debug
import time
import "golang.org/x/exp/slog"

// A Middleware is a func that wraps an http.Handler.
export type Middleware = (http::Handler) -> http::Handler

// Chain creates a new Middleware that applies a sequence of Middlewares, so
// that they execute in the given order when handling an http request.
//
// In other words, Chain(m1, m2)(handler) = m1(m2(handler))
//
// A similar pattern is used in e.g. github.com/justinas/alice:
// https://github.com/justinas/alice/blob/ce87934/chain.go#L45
export function chain(middlewares: [Middleware]...) -> Middleware {
    return function(mutable h: http::Handler) -> http::Handler {
        for i in 0..<middlewares.length() {
            h = middlewares[middlewares.length() - 1 - i](h)
        }
        return h
    }
}

// Log is a middleware that logs request start, end, duration, and status.
export function log(logger: &slog::Logger) -> Middleware {
    return function(h: http::Handler) -> http::Handler {
        return (function(w: http::ResponseWriter, r: &http::Request) {
            let start = time::now()
            let ctx = r.context()
            let l = logger.with(slog::string_val("method", r.method), slog::string_val("uri", r.request_uri))
            l.info_context(ctx, "request start")
            let w2 = &StatusRecorder { ResponseWriter: w, status: 200 }
            h.serve_http(w2, r)
            let mutable level = slog::LEVEL_INFO
            let mutable msg = "request end"
            when w2.status / 100 is {
                5 => {
                    level = slog::LEVEL_ERROR
                    msg = "request error"
                }
                4 => {
                    level = slog::LEVEL_WARN
                    msg = "request rejected"
                }
            }
            l.log(ctx, level, msg, slog::int_val("status", w2.status), slog::duration("duration", time::since(start)))
        } as http::HandlerFunc)
    }
}

// Recover is a middleware that recovers from panics in the delegate
// handler and prints a stack trace.
export function recover() -> Middleware {
    return function(h: http::Handler) -> http::Handler {
        return (function(w: http::ResponseWriter, r: &http::Request) {
            defer function() {
                {
                    let err = recover()
                    if err != nil {
                        http::error_val(w, http::status_text(http::STATUS_INTERNAL_SERVER_ERROR), http::STATUS_INTERNAL_SERVER_ERROR)
                        slog::error_val(r.request_uri, fmt::errorf("panic(\"%s\")", err))
                        fmt::println((debug::stack() as string))
                    }
                }
            }()
            h.serve_http(w, r)
        } as http::HandlerFunc)
    }
}

// RequestSize limits the size of incoming request bodies.
export function request_size(n: int64) -> Middleware {
    return function(h: http::Handler) -> http::Handler {
        return (function(w: http::ResponseWriter, mutable r: &http::Request) {
            r.body = http::max_bytes_reader(w, r.body, n)
            h.serve_http(w, r)
        } as http::HandlerFunc)
    }
}

struct StatusRecorder {
    export ResponseWriter: http::ResponseWriter,
    status: integer,
}

export function (recv_target: StatusRecorder).header() -> http::Header {
    return recv_target.ResponseWriter.header()
}

export function (recv_target: StatusRecorder).write(arg_0: [byte]) -> (integer, Error) {
    return recv_target.ResponseWriter.write(arg_0)
}

export function (mutable rec: &StatusRecorder).write_header(code: integer) {
    rec.status = code
    rec.ResponseWriter.write_header(code)
}

// Timeout returns a new Middleware that times out each request after the given
// duration.
export function timeout(d: time::Duration) -> Middleware {
    return function(h: http::Handler) -> http::Handler {
        return (function(w: http::ResponseWriter, r: &http::Request) {
            http::timeout_handler(h, d, "request timed out").serve_http(w, r)
        } as http::HandlerFunc)
    }
}

// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module gensupport

import context
import encoding.json
import errors
import fmt
import net.http
import strings
import time
import "github.com/google/uuid"
import "github.com/googleapis/gax-go/v2"
import "github.com/googleapis/gax-go/v2/callctx"

// Use this error type to return an error which allows introspection of both
// the context error and the error from the service.
struct WrappedCallErr {
    ctx_err: Error,
    wrapped_err: Error,
}

export function (e: WrappedCallErr).error() -> string {
    return fmt::sprintf("retry failed with %v; last error: %v", e.ctx_err, e.wrapped_err)
}

export function (e: WrappedCallErr).unwrap() -> Error {
    return e.wrapped_err
}

// Is allows errors.Is to match the error from the call as well as context
// sentinel errors.
export function (e: WrappedCallErr).is(target: Error) -> boolean {
    return errors::is(e.ctx_err, target) or errors::is(e.wrapped_err, target)
}

// SendRequest sends a single HTTP request using the given client.
// If ctx is non-nil, it calls all hooks, then sends the request with
// req.WithContext, then calls any functions returned by the hooks in
// reverse order.
export function send_request(ctx: context::Context, client: &http::Client, req: &http::Request) -> (&http::Response, Error) {
    if ctx != nil {
        let headers = callctx::headers_from_context(ctx)
        for (k, vals) in headers {
            for v in vals {
                req.header.add(k, v)
            }
        }
    }
    {
        let (_, ok) = req.header["Accept-Encoding"]
        if ok {
            return (nil, errors::new("google api: custom Accept-Encoding headers not allowed"))
        }
    }
    if ctx == nil {
        return client.do(req)
    }
    return send(ctx, client, req)
}

function send(ctx: context::Context, mutable client: &http::Client, req: &http::Request) -> (&http::Response, Error) {
    if client == nil {
        client = http::default_client
    }
    let (resp, mutable err) = client.do(req.with_context(ctx))
    if err != nil {
        wait race {
            ctx.done().receive() => {
                err = ctx.err()
            }
            _ => {
            }
        }
    }
    return (resp, err)
}

// SendRequestWithRetry sends a single HTTP request using the given client,
// with retries if a retryable error is returned.
// If ctx is non-nil, it calls all hooks, then sends the request with
// req.WithContext, then calls any functions returned by the hooks in
// reverse order.
export function send_request_with_retry(ctx: context::Context, client: &http::Client, req: &http::Request, retry: &RetryConfig) -> (&http::Response, Error) {
    if ctx != nil {
        let headers = callctx::headers_from_context(ctx)
        for (k, vals) in headers {
            for v in vals {
                req.header.add(k, v)
            }
        }
    }
    {
        let (_, ok) = req.header["Accept-Encoding"]
        if ok {
            return (nil, errors::new("google api: custom Accept-Encoding headers not allowed"))
        }
    }
    if ctx == nil {
        return client.do(req)
    }
    return send_and_retry(ctx, client, req, retry)
}

function send_and_retry(ctx: context::Context, mutable client: &http::Client, mutable req: &http::Request, retry: &RetryConfig) -> (&http::Response, Error) {
    if client == nil {
        client = http::default_client
    }
    let mutable resp: &http::Response = nil
    let mutable err: Error = nil
    let mutable attempts = 1
    let invocation_id = uuid::new().string()
    let base_x_goog_header = req.header.get("X-Goog-Api-Client")
    let mutable pause: time::Duration = 0
    let mutable bo: Backoff = nil
    if (retry != nil) and (retry.backoff_field != nil) {
        bo = &gax::Backoff { initial: retry.backoff_field.initial, max: retry.backoff_field.max, multiplier: retry.backoff_field.multiplier }
    } else {
        bo = backoff()
    }
    let error_func = retry.error_func()
    loop {
        let t = time::new_timer(pause)
        wait race {
            ctx.done().receive() => {
                t.stop()
                if err != nil {
                    return (resp, WrappedCallErr { ctx_err: ctx.err(), wrapped_err: err })
                }
                return (resp, ctx.err())
            }
            t.c.receive() => {
            }
        }
        if ctx.err() != nil {
            if err != nil {
                return (resp, WrappedCallErr { ctx_err: ctx.err(), wrapped_err: err })
            }
            return (resp, ctx.err())
        }
        let invocation_header = fmt::sprintf("gccl-invocation-id/%s gccl-attempt-count/%d", invocation_id, attempts)
        let x_goog_header = strings::join(([string]) { invocation_header, base_x_goog_header }, " ")
        req.header.set("X-Goog-Api-Client", x_goog_header)
        req.header.set("X-Goog-Gcs-Idempotency-Token", invocation_id)
        (resp, err) = client.do(req.with_context(ctx))
        let mutable status: integer = 0
        if resp != nil {
            status = resp.status_code
        }
        if (req.get_body == nil) or not error_func(status, err) {
            break
        }
        attempts += 1
        let mutable err_body: Error = nil
        (req.body, err_body) = req.get_body()
        if err_body != nil {
            break
        }
        pause = bo.pause()
        if (resp != nil) and (resp.body != nil) {
            resp.body.close()
        }
    }
    return (resp, err)
}

// DecodeResponse decodes the body of res into target. If there is no body,
// target is unchanged.
export function decode_response(target: any, res: &http::Response) -> Error {
    if res.status_code == http::STATUS_NO_CONTENT {
        return nil
    }
    return json::new_decoder(res.body).decode(target)
}

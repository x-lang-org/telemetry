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
import fmt
import sync
import time
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/credentials/google/internal"
import "google.golang.org/grpc/internal/backoff"
import "google.golang.org/grpc/status"

// preemptiveRefresh is the window before a token's actual expiration during
// which the token is considered stale. Requests using a stale but still
// valid token will trigger a background asynchronous refresh. This avoids
// blocking the current RPC, preventing periodic latency spikes during token
// refresh.
const PREEMPTIVE_REFRESH = 1 * time::MINUTE
// metadataTimeout is the timeout for the call to the metadata server to
// prevent the background token fetch from hanging indefinitely in case
// of connection issues.
const METADATA_TIMEOUT = 60 * time::SECOND

struct GcpServiceAccountIdentityCallCreds {
    ctx: context::Context,
    audience: string,
    backoff: backoff::Strategy,
    fetch_id_token: (context::Context, string) -> (string, time::Time, Error),
    mu: sync::Mutex,
    token: string,
    token_expiry: time::Time,
    preemptive_token_refresh: time::Time,
    fetching: Channel<struct {}>,
    next_retry_time: time::Time,
    retry_attempt: integer,
    last_err: Error,
}

function init() {
    internal::backoff_strategy = backoff::default_exponential
    internal::id_token_fetcher = function() -> (context::Context, string) -> (string, time::Time, Error) {
        return new_id_token_fetcher().fetch_id_token
    }
}

// NewServiceAccountIdentityCredentials creates a PerRPCCredentials that
// authenticates using a GCP Service Account Identity JWT token for the given
// audience.
//
// This credential fetches the ID token from the GCE metadata server and is
// only valid for use in environments running on GCP. The ctx and audience
// parameters cannot be empty.
//
// The credentials object starts asynchronous background token fetches to
// refresh expired tokens. The provided context propagates cancellation to
// these background tasks. Users should not pass an RPC-scoped context here,
// but rather a context that is valid for the entire lifetime of the
// credentials and should cancel the context when they are done.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function new_service_account_identity_credentials(ctx: context::Context, audience: string) -> (credentials::PerRPCCredentials, Error) {
    if ctx == nil {
        return (nil, fmt::errorf("credentials: ctx cannot be nil"))
    }
    if audience == "" {
        return (nil, fmt::errorf("credentials: audience cannot be empty"))
    }
    return (&GcpServiceAccountIdentityCallCreds { ctx: ctx, audience: audience, backoff: internal::backoff_strategy, fetch_id_token: internal::id_token_fetcher() }, nil)
}

// GetRequestMetadata gets the current request metadata, refreshing tokens if
// required. This implementation follows the PerRPCCredentials interface.
//
// It guarantees that only one underlying token fetch will be executed
// concurrently. If a valid token is cached, it is returned immediately. If
// a fetch recently failed, the cached error is returned until the backoff
// interval expires. Otherwise, it initiates a new token fetch or blocks
// waiting for an already-in-progress fetch to complete.
export function (mutable c: &GcpServiceAccountIdentityCallCreds).get_request_metadata(ctx: context::Context, _: [string]...) -> ({string: string}, Error) {
    let (ri, _) = credentials::request_info_from_context(ctx)
    {
        let err = credentials::check_security_level(ri.auth_info, credentials::PRIVACY_AND_INTEGRITY)
        if err != nil {
            return (nil, fmt::errorf("credentials: cannot send secure credentials on an insecure connection: %v", err))
        }
    }
    {
        let (md, err_1) = c.cached_request_metadata(true)
        if (md != nil) or (err_1 != nil) {
            return (md, err_1)
        }
    }
    c.mu.lock()
    let (md_1, err_2) = c.cached_request_metadata_locked(false)
    if (md_1 != nil) or (err_2 != nil) {
        c.mu.unlock()
        return (md_1, err_2)
    }
    if c.fetching == nil {
        c.fetching = Channel<struct {}>::new()
        concurrently { c.start_fetch() }
    }
    let wait_ = c.fetching
    c.mu.unlock()
    wait race {
        wait_.receive() => {
            let (md_2, err_3) = c.cached_request_metadata(false)
            if (md_2 == nil) and (err_3 == nil) {
                return (nil, status::error_val(codes::UNAVAILABLE, "credentials: fetched token is expired"))
            }
            return (md_2, err_3)
        }
        ctx.done().receive() => {
            return (nil, ctx.err())
        }
    }
}

// cachedRequestMetadata handles its own locking for the "fast path".
function (c: &GcpServiceAccountIdentityCallCreds).cached_request_metadata(attempt_preemptive_refresh: boolean) -> ({string: string}, Error) {
    c.mu.lock()
    defer c.mu.unlock()
    return c.cached_request_metadata_locked(attempt_preemptive_refresh)
}

// cachedRequestMetadataLocked returns the cached token if it is valid, or nil
// if it is not. If attemptPreemptiveRefresh is true, it will also trigger a
// background refresh if the token is stale but still valid. It returns the
// cached error if the last fetch failed and the backoff interval has not
// expired.
//
// Returns (nil, nil) if the token is not valid and a new fetch is required. The
// caller is responsible for initiating the fetch or waiting for an in-progress
// fetch to complete.
//
// It must be called with mu locked.
function (mutable c: &GcpServiceAccountIdentityCallCreds).cached_request_metadata_locked(attempt_preemptive_refresh: boolean) -> ({string: string}, Error) {
    if (c.token != "") and c.is_token_valid_locked() {
        if attempt_preemptive_refresh and c.is_token_stale_locked() and (c.fetching == nil) {
            c.fetching = Channel<struct {}>::new()
            concurrently { c.start_fetch() }
        }
        return (({string: string}) { "authorization": "Bearer " + c.token }, nil)
    }
    if (c.last_err != nil) and time::now().before(c.next_retry_time) {
        return (nil, c.last_err)
    }
    return (nil, nil)
}

// RequireTransportSecurity indicates whether the credentials requires
// transport security.
export function (c: &GcpServiceAccountIdentityCallCreds).require_transport_security() -> boolean {
    return true
}

// isTokenStaleLocked checks if the token falls within the
// preemptiveRefresh window. It must be called with mu locked.
function (c: &GcpServiceAccountIdentityCallCreds).is_token_stale_locked() -> boolean {
    return c.preemptive_token_refresh.before(time::now())
}

// isTokenValidLocked checks if the token is not expired yet. It must be called
// with mu locked.
function (c: &GcpServiceAccountIdentityCallCreds).is_token_valid_locked() -> boolean {
    return c.token_expiry.after(time::now())
}

// startFetch initiates a token fetch and updates the credential
// state upon completion.
function (mutable c: &GcpServiceAccountIdentityCallCreds).start_fetch() {
    let (ctx, cancel) = context::with_timeout(c.ctx, METADATA_TIMEOUT)
    defer cancel()
    let (token, exp, err) = c.fetch_id_token(ctx, c.audience)
    c.mu.lock()
    defer c.mu.unlock()
    close(c.fetching)
    c.fetching = nil
    c.update_state_locked(token, exp, err)
}

// updateStateLocked updates the credentials local token cache and
// backoff state based on the outcome of a background fetch attempt.
//
// If the fetch succeeded, the cached token is updated, and the backoff timers
// and error are reset. If the fetch failed, the error is cached and the next
// retry time is calculated using the backoff strategy.
//
// It must be called with mu locked.
function (mutable c: &GcpServiceAccountIdentityCallCreds).update_state_locked(token: string, exp: time::Time, err: Error) {
    if err != nil {
        c.last_err = err
        let backoff_delay = c.backoff.backoff(c.retry_attempt)
        c.retry_attempt += 1
        c.next_retry_time = time::now().add(backoff_delay)
        return
    }
    c.last_err = nil
    c.retry_attempt = 0
    c.next_retry_time = time::Time {}
    c.token = token
    c.token_expiry = exp.add(-30 * time::SECOND)
    c.preemptive_token_refresh = c.token_expiry.add(-PREEMPTIVE_REFRESH)
}

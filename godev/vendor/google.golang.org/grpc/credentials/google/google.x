/*
 *
 * Copyright 2018 gRPC authors.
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

// Package google defines credentials for google cloud services.

module google

import context
import fmt
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/credentials/alts"
import "google.golang.org/grpc/credentials/oauth"
import "google.golang.org/grpc/grpclog"
import "google.golang.org/grpc/internal"

const DEFAULT_CLOUD_PLATFORM_SCOPE = "https://www.googleapis.com/auth/cloud-platform"

let logger = grpclog::component("credentials")

// DefaultCredentialsOptions constructs options to build DefaultCredentials.
export struct DefaultCredentialsOptions {
    export per_rpc_creds: credentials::PerRPCCredentials `json:"PerRPCCreds" xml:"PerRPCCreds,xdefault"`,
    export alts_per_rpc_creds: credentials::PerRPCCredentials `json:"ALTSPerRPCCreds" xml:"ALTSPerRPCCreds,xdefault"`,
}

// NewDefaultCredentialsWithOptions returns a credentials bundle that is
// configured to work with google services.
//
// This API is experimental.
export function new_default_credentials_with_options(mutable opts: DefaultCredentialsOptions) -> credentials::Bundle {
    if opts.per_rpc_creds == nil {
        let mutable err: Error = nil
        (opts.per_rpc_creds, err) = new_adc(context::todo())
        if err != nil {
            logger.warningf("NewDefaultCredentialsWithOptions: failed to create application oauth: %v", err)
        }
    }
    if opts.alts_per_rpc_creds != nil {
        opts.per_rpc_creds = &DualPerRPCCreds { per_rpc_creds: opts.per_rpc_creds, alts_per_rpc_creds: opts.alts_per_rpc_creds }
    }
    let c = &Creds { opts: opts }
    let (bundle, mutable err_1) = c.new_with_mode(internal::CREDS_BUNDLE_MODE_FALLBACK)
    if err_1 != nil {
        logger.warningf("NewDefaultCredentialsWithOptions: failed to create new creds: %v", err_1)
    }
    return bundle
}

// NewDefaultCredentials returns a credentials bundle that is configured to work
// with google services.
//
// This API is experimental.
export function new_default_credentials() -> credentials::Bundle {
    return new_default_credentials_with_options(DefaultCredentialsOptions {})
}

// NewComputeEngineCredentials returns a credentials bundle that is configured to work
// with google services. This API must only be used when running on GCE. Authentication configured
// by this API represents the GCE VM's default service account.
//
// This API is experimental.
export function new_compute_engine_credentials() -> credentials::Bundle {
    return new_default_credentials_with_options(DefaultCredentialsOptions { per_rpc_creds: oauth::new_compute_engine() })
}

// creds implements credentials.Bundle.
struct Creds {
    opts: DefaultCredentialsOptions,
    mode: string,
    transport_creds: credentials::TransportCredentials,
    per_rpc_creds: credentials::PerRPCCredentials,
}

export function (c: &Creds).transport_credentials() -> credentials::TransportCredentials {
    return c.transport_creds
}

export function (c: &Creds).per_rpc_credentials() -> credentials::PerRPCCredentials {
    if c == nil {
        return nil
    }
    return c.per_rpc_creds
}

let new_tls = function() -> credentials::TransportCredentials {
    return credentials::new_tls(nil)
}
let new_alts = function() -> credentials::TransportCredentials {
    return alts::new_client_creds(alts::default_client_options())
}
let new_adc = function(ctx: context::Context) -> (credentials::PerRPCCredentials, Error) {
    return oauth::new_application_default(ctx, DEFAULT_CLOUD_PLATFORM_SCOPE)
}

// NewWithMode should make a copy of Bundle, and switch mode. Modifying the
// existing Bundle may cause races.
export function (c: &Creds).new_with_mode(mode: string) -> (credentials::Bundle, Error) {
    let mutable new_creds = &Creds { opts: c.opts, mode: mode }
    when mode is {
        internal::CREDS_BUNDLE_MODE_FALLBACK => {
            new_creds.transport_creds = new_cluster_transport_creds(new_tls(), new_alts())
        }
        internal::CREDS_BUNDLE_MODE_BACKEND_FROM_BALANCER | internal::CREDS_BUNDLE_MODE_BALANCER => {
            new_creds.transport_creds = new_alts()
        }
        _ => {
            return (nil, fmt::errorf("unsupported mode: %v", mode))
        }
    }
    if (mode == internal::CREDS_BUNDLE_MODE_FALLBACK) or (mode == internal::CREDS_BUNDLE_MODE_BACKEND_FROM_BALANCER) {
        new_creds.per_rpc_creds = new_creds.opts.per_rpc_creds
    }
    return (new_creds, nil)
}

// dualPerRPCCreds implements credentials.PerRPCCredentials by embedding the
// fallback PerRPCCredentials and the ALTS one. It pickes one of them based on
// the channel type.
struct DualPerRPCCreds {
    per_rpc_creds: credentials::PerRPCCredentials,
    alts_per_rpc_creds: credentials::PerRPCCredentials,
}

export function (d: &DualPerRPCCreds).get_request_metadata(ctx: context::Context, uri: [string]...) -> ({string: string}, Error) {
    let (ri, ok) = credentials::request_info_from_context(ctx)
    if not ok {
        return (nil, fmt::errorf("request info not found from context"))
    }
    {
        let auth_type = ri.auth_info.auth_type()
        if auth_type == "alts" {
            return d.alts_per_rpc_creds.get_request_metadata(ctx, uri...)
        }
    }
    return d.per_rpc_creds.get_request_metadata(ctx, uri...)
}

export function (d: &DualPerRPCCreds).require_transport_security() -> boolean {
    return d.alts_per_rpc_creds.require_transport_security() or d.per_rpc_creds.require_transport_security()
}

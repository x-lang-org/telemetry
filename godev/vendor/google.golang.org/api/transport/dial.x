// Copyright 2015 Google LLC.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module transport

import context
import net.http
import "golang.org/x/oauth2/google"
import "google.golang.org/grpc"
import "google.golang.org/api/internal"
import "google.golang.org/api/option"
import "google.golang.org/api/transport/grpc" as gtransport
import "google.golang.org/api/transport/http" as htransport

// NewHTTPClient returns an HTTP client for use communicating with a Google cloud
// service, configured with the given ClientOptions. It also returns the endpoint
// for the service as specified in the options.
export function new_http_client(ctx: context::Context, opts: [option::ClientOption]...) -> (&http::Client, string, Error) {
    return htransport::new_client(ctx, opts...)
}

// DialGRPC returns a GRPC connection for use communicating with a Google cloud
// service, configured with the given ClientOptions.
export function dial_grpc(ctx: context::Context, opts: [option::ClientOption]...) -> (&grpc::ClientConn, Error) {
    return gtransport::dial(ctx, opts...)
}

// DialGRPCInsecure returns an insecure GRPC connection for use communicating
// with fake or mock Google cloud service implementations, such as emulators.
// The connection is configured with the given ClientOptions.
export function dial_grpc_insecure(ctx: context::Context, opts: [option::ClientOption]...) -> (&grpc::ClientConn, Error) {
    return gtransport::dial_insecure(ctx, opts...)
}

// Creds constructs a google.Credentials from the information in the options,
// or obtains the default credentials in the same way as google.FindDefaultCredentials.
export function creds(ctx: context::Context, opts: [option::ClientOption]...) -> (&google::Credentials, Error) {
    let ds: internal::DialSettings = internal::DialSettings {}
    for opt in opts {
        opt.apply(&ds)
    }
    return internal::creds(ctx, &ds)
}

// Copyright 2020 Google LLC.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package cert contains certificate tools for Google API clients.
// This package is intended to be used with crypto/tls.Config.GetClientCertificate.
//
// The certificates can be used to satisfy Google's Endpoint Validation.
// See https://cloud.google.com/endpoint-verification/docs/overview
//
// This package is not intended for use by end developers. Use the
// google.golang.org/api/option package to configure API clients.

module cert

import crypto.tls
import errors
import sync

// defaultCertData holds all the variables pertaining to
// the default certficate source created by DefaultSource.
//
// A singleton model is used to allow the source to be reused
// by the transport layer.
struct DefaultCertData {
    once: sync::Once,
    source: Source,
    err: Error,
}

let mutable default_cert: DefaultCertData

// Source is a function that can be passed into crypto/tls.Config.GetClientCertificate.
export type Source = (&tls::CertificateRequestInfo) -> (&tls::Certificate, Error)

// errSourceUnavailable is a sentinel error to indicate certificate source is unavailable.
let err_source_unavailable = errors::new("certificate source is unavailable")

// DefaultSource returns a certificate source using the preferred EnterpriseCertificateProxySource.
// If EnterpriseCertificateProxySource is not available, fall back to the legacy SecureConnectSource.
//
// If neither source is available (due to missing configurations), a nil Source and a nil Error are
// returned to indicate that a default certificate source is unavailable.
export function default_source() -> (Source, Error) {
    default_cert.once.do(function() {
        (default_cert.source, default_cert.err) = new_enterprise_certificate_proxy_source("")
        if errors::is(default_cert.err, err_source_unavailable) {
            (default_cert.source, default_cert.err) = new_secure_connect_source("")
            if errors::is(default_cert.err, err_source_unavailable) {
                (default_cert.source, default_cert.err) = (nil, nil)
            }
        }
    })
    return (default_cert.source, default_cert.err)
}

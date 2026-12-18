// Copyright 2022 Google LLC.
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
import "github.com/googleapis/enterprise-certificate-proxy/client"

struct EcpSource {
    key: &client::Key,
}

// NewEnterpriseCertificateProxySource creates a certificate source
// using the Enterprise Certificate Proxy client, which delegates
// certifcate related operations to an OS-specific "signer binary"
// that communicates with the native keystore (ex. keychain on MacOS).
//
// The configFilePath points to a config file containing relevant parameters
// such as the certificate issuer and the location of the signer binary.
// If configFilePath is empty, the client will attempt to load the config from
// a well-known gcloud location.
export function new_enterprise_certificate_proxy_source(config_file_path: string) -> (Source, Error) {
    let (key, err) = client::cred(config_file_path)
    if err != nil {
        if errors::is(err, client::err_cred_unavailable) {
            return (nil, err_source_unavailable)
        }
        return (nil, err)
    }
    return ((&EcpSource { key: key }).get_client_certificate, nil)
}

function (s: &EcpSource).get_client_certificate(info: &tls::CertificateRequestInfo) -> (&tls::Certificate, Error) {
    let mutable cert: tls::Certificate = tls::Certificate {}
    cert.private_key = s.key
    cert.certificate = s.key.certificate_chain()
    return (&cert, nil)
}

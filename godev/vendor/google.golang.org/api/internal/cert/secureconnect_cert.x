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
import crypto.x509
import encoding.json
import errors
import fmt
import os
import os.exec
import os.user
import path.filepath
import sync
import time

const METADATA_PATH = ".secureConnect"
const METADATA_FILE = "context_aware_metadata.json"

struct SecureConnectSource {
    metadata: SecureConnectMetadata,
    cached_cert_mutex: sync::Mutex,
    cached_cert: &tls::Certificate,
}

struct SecureConnectMetadata {
    export cmd: [string] `json:"cert_provider_command" xml:"Cmd,xdefault"`,
}

// NewSecureConnectSource creates a certificate source using
// the Secure Connect Helper and its associated metadata file.
//
// The configFilePath points to the location of the context aware metadata file.
// If configFilePath is empty, use the default context aware metadata location.
export function new_secure_connect_source(mutable config_file_path: string) -> (Source, Error) {
    if config_file_path == "" {
        let (user_1, err) = user::current()
        if err != nil {
            return (nil, err_source_unavailable)
        }
        config_file_path = filepath::join(user_1.home_dir, METADATA_PATH, METADATA_FILE)
    }
    let (file, err_1) = os::read_file(config_file_path)
    if err_1 != nil {
        if errors::is(err_1, os::err_not_exist) {
            return (nil, err_source_unavailable)
        }
        return (nil, err_1)
    }
    let metadata: SecureConnectMetadata = SecureConnectMetadata {}
    {
        let err_2 = json::unmarshal(file, &metadata)
        if err_2 != nil {
            return (nil, fmt::errorf("cert: could not parse JSON in %q: %w", config_file_path, err_2))
        }
    }
    {
        let err_3 = validate_metadata(metadata)
        if err_3 != nil {
            return (nil, fmt::errorf("cert: invalid config in %q: %w", config_file_path, err_3))
        }
    }
    return ((&SecureConnectSource { metadata: metadata }).get_client_certificate, nil)
}

function validate_metadata(metadata: SecureConnectMetadata) -> Error {
    if metadata.cmd.length() == 0 {
        return errors::new("empty cert_provider_command")
    }
    return nil
}

function (mutable s: &SecureConnectSource).get_client_certificate(info: &tls::CertificateRequestInfo) -> (&tls::Certificate, Error) {
    s.cached_cert_mutex.lock()
    defer s.cached_cert_mutex.unlock()
    if (s.cached_cert != nil) and not is_certificate_expired(s.cached_cert) {
        return (s.cached_cert, nil)
    }
    {
        let mutable i = 0
        while i < s.metadata.cmd.length() {
            s.metadata.cmd[i] = os::expand_env(s.metadata.cmd[i])
            i += 1
        }
    }
    let command = s.metadata.cmd
    let (data, mutable err) = exec::command(command[0], command[1..]...).output()
    if err != nil {
        return (nil, err)
    }
    let (cert, _tmp) = tls::x509_key_pair(data, data)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    s.cached_cert = &cert
    return (&cert, nil)
}

// isCertificateExpired returns true if the given cert is expired or invalid.
function is_certificate_expired(cert: &tls::Certificate) -> boolean {
    if cert.certificate.length() == 0 {
        return true
    }
    let (parsed, err) = x509::parse_certificate(cert.certificate[0])
    if err != nil {
        return true
    }
    return time::now().after(parsed.not_after)
}

// Copyright 2023 Google LLC.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module internal

import encoding.json
import log
import sync
import time
import "cloud.google.com/go/compute/metadata"

const CONFIG_ENDPOINT_SUFFIX = "instance/platform-security/auto-mtls-configuration"

// The period an MTLS config can be reused before needing refresh.
let config_expiry = time::HOUR

// GetS2AAddress returns the S2A address to be reached via plaintext connection.
export function get_s2_a_address() -> string {
    let (c, err) = get_metadata_mtls_auto_config().config()
    if err != nil {
        return ""
    }
    if not c.valid() {
        return ""
    }
    return c.s2_a.plaintext_address
}

interface MtlsConfigSource {
    function config() -> (&MtlsConfig, Error)
}

// mdsMTLSAutoConfigSource is an instance of reuseMTLSConfigSource, with metadataMTLSAutoConfig as its config source.
let mutable mds_mtls_auto_config_source: MtlsConfigSource
let mutable once: sync::Once

// getMetadataMTLSAutoConfig returns mdsMTLSAutoConfigSource, which is backed by config from MDS with auto-refresh.
function get_metadata_mtls_auto_config() -> MtlsConfigSource {
    once.do(function() {
        mds_mtls_auto_config_source = &ReuseMTLSConfigSource { src: &MetadataMTLSAutoConfig {} }
    })
    return mds_mtls_auto_config_source
}

// reuseMTLSConfigSource caches a valid version of mtlsConfig, and uses `src` to refresh upon config expiry.
// It implements the mtlsConfigSource interface, so calling Config() on it returns an mtlsConfig.
struct ReuseMTLSConfigSource {
    src: MtlsConfigSource,
    mu: sync::Mutex,
    config_field: &MtlsConfig,
}

export function (mutable cs: &ReuseMTLSConfigSource).config() -> (&MtlsConfig, Error) {
    cs.mu.lock()
    defer cs.mu.unlock()
    if cs.config_field.valid() {
        return (cs.config_field, nil)
    }
    let (c, err) = cs.src.config()
    if err != nil {
        return (nil, err)
    }
    cs.config_field = c
    return (c, nil)
}

// metadataMTLSAutoConfig is an implementation of the interface mtlsConfigSource
// It has the logic to query MDS and return an mtlsConfig
struct MetadataMTLSAutoConfig {
}

let http_get_metadata_mtls_config = function() -> (string, Error) {
    return metadata::get(CONFIG_ENDPOINT_SUFFIX)
}

export function (cs: &MetadataMTLSAutoConfig).config() -> (&MtlsConfig, Error) {
    let (resp, mutable err) = http_get_metadata_mtls_config()
    if err != nil {
        log::printf("querying MTLS config from MDS endpoint failed: %v", err)
        return (default_mtls_config(), nil)
    }
    let mutable config: MtlsConfig = MtlsConfig {}
    err = json::unmarshal((resp as [byte]), &config)
    if err != nil {
        log::printf("unmarshalling MTLS config from MDS endpoint failed: %v", err)
        return (default_mtls_config(), nil)
    }
    if config.s2_a == nil {
        log::printf("returned MTLS config from MDS endpoint is invalid: %v", config)
        return (default_mtls_config(), nil)
    }
    config.expiry = time::now().add(config_expiry)
    return (&config, nil)
}

function default_mtls_config() -> &MtlsConfig {
    return &MtlsConfig { s2_a: &S2aAddresses { plaintext_address: "", mtls_address: "" }, expiry: time::now().add(config_expiry) }
}

// s2aAddresses contains the plaintext and/or MTLS S2A addresses.
struct S2aAddresses {
    export plaintext_address: string `json:"plaintext_address" xml:"PlaintextAddress,xdefault"`,
    export mtls_address: string `json:"mtls_address" xml:"MTLSAddress,xdefault"`,
}

// mtlsConfig contains the configuration for establishing MTLS connections with Google APIs.
struct MtlsConfig {
    export s2_a: &S2aAddresses `json:"s2a" xml:"S2A,xdefault"`,
    export expiry: time::Time `json:"Expiry" xml:"Expiry,xdefault"`,
}

export function (c: &MtlsConfig).valid() -> boolean {
    return (c != nil) and (c.s2_a != nil) and not c.expired()
}

function (c: &MtlsConfig).expired() -> boolean {
    return c.expiry.before(time::now())
}

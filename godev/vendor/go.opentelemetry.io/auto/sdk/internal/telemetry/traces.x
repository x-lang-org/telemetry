// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module telemetry

import bytes as bytes_pkg
import encoding.json
import errors
import fmt
import io

// Traces represents the traces data that can be stored in a persistent storage,
// OR can be embedded by other protocols that transfer OTLP traces data but do
// not implement the OTLP protocol.
//
// The main difference between this message and collector protocol is that
// in this message there will not be any "control" or "metadata" specific to
// OTLP protocol.
//
// When new fields are added into this message, the OTLP request MUST be updated
// as well.
export struct Traces {
    export resource_spans: [&ResourceSpans] `json:"resourceSpans,omitempty" xml:"ResourceSpans,xdefault"`,
}

// UnmarshalJSON decodes the OTLP formatted JSON contained in data into td.
export function (td: &Traces).unmarshal_json(data: [byte]) -> Error {
    let decoder = json::new_decoder(bytes_pkg::new_reader(data))
    let (t, mutable err) = decoder.token()
    if err != nil {
        return err
    }
    if t != ('{' as json::Delim) {
        return errors::new("invalid TracesData type")
    }
    while decoder.more() {
        let (key_iface, mutable err_1) = decoder.token()
        if err_1 != nil {
            if errors::is(err_1, io::eof) {
                return nil
            }
            return err_1
        }
        let (key, ok) = try_as<string>(key_iface)
        if not ok {
            return fmt::errorf("invalid TracesData field: %#v", key_iface)
        }
        when key is {
            "resourceSpans" | "resource_spans" => {
                err_1 = decoder.decode(&td.resource_spans)
            }
            _ => {
            }
        }
        if err_1 != nil {
            return err_1
        }
    }
    return nil
}

// ResourceSpans is a collection of ScopeSpans from a Resource.
export struct ResourceSpans {
    export resource: Resource `json:"resource" xml:"Resource,xdefault"`,
    export scope_spans: [&ScopeSpans] `json:"scopeSpans,omitempty" xml:"ScopeSpans,xdefault"`,
    export schema_url: string `json:"schemaUrl,omitempty" xml:"SchemaURL,xdefault"`,
}

// UnmarshalJSON decodes the OTLP formatted JSON contained in data into rs.
export function (rs: &ResourceSpans).unmarshal_json(data: [byte]) -> Error {
    let decoder = json::new_decoder(bytes_pkg::new_reader(data))
    let (t, mutable err) = decoder.token()
    if err != nil {
        return err
    }
    if t != ('{' as json::Delim) {
        return errors::new("invalid ResourceSpans type")
    }
    while decoder.more() {
        let (key_iface, mutable err_1) = decoder.token()
        if err_1 != nil {
            if errors::is(err_1, io::eof) {
                return nil
            }
            return err_1
        }
        let (key, ok) = try_as<string>(key_iface)
        if not ok {
            return fmt::errorf("invalid ResourceSpans field: %#v", key_iface)
        }
        when key is {
            "resource" => {
                err_1 = decoder.decode(&rs.resource)
            }
            "scopeSpans" | "scope_spans" => {
                err_1 = decoder.decode(&rs.scope_spans)
            }
            "schemaUrl" | "schema_url" => {
                err_1 = decoder.decode(&rs.schema_url)
            }
            _ => {
            }
        }
        if err_1 != nil {
            return err_1
        }
    }
    return nil
}

// ScopeSpans is a collection of Spans produced by an InstrumentationScope.
export struct ScopeSpans {
    export scope: &Scope `json:"scope" xml:"Scope,xdefault"`,
    export spans: [&Span] `json:"spans,omitempty" xml:"Spans,xdefault"`,
    export schema_url: string `json:"schemaUrl,omitempty" xml:"SchemaURL,xdefault"`,
}

// UnmarshalJSON decodes the OTLP formatted JSON contained in data into ss.
export function (ss: &ScopeSpans).unmarshal_json(data: [byte]) -> Error {
    let decoder = json::new_decoder(bytes_pkg::new_reader(data))
    let (t, mutable err) = decoder.token()
    if err != nil {
        return err
    }
    if t != ('{' as json::Delim) {
        return errors::new("invalid ScopeSpans type")
    }
    while decoder.more() {
        let (key_iface, mutable err_1) = decoder.token()
        if err_1 != nil {
            if errors::is(err_1, io::eof) {
                return nil
            }
            return err_1
        }
        let (key, ok) = try_as<string>(key_iface)
        if not ok {
            return fmt::errorf("invalid ScopeSpans field: %#v", key_iface)
        }
        when key is {
            "scope" => {
                err_1 = decoder.decode(&ss.scope)
            }
            "spans" => {
                err_1 = decoder.decode(&ss.spans)
            }
            "schemaUrl" | "schema_url" => {
                err_1 = decoder.decode(&ss.schema_url)
            }
            _ => {
            }
        }
        if err_1 != nil {
            return err_1
        }
    }
    return nil
}

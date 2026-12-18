// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module telemetry

import bytes as bytes_pkg
import encoding.json
import errors
import fmt
import io

// Scope is the identifying values of the instrumentation scope.
export struct Scope {
    export name: string `json:"name,omitempty" xml:"Name,xdefault"`,
    export version: string `json:"version,omitempty" xml:"Version,xdefault"`,
    export attrs: [Attr] `json:"attributes,omitempty" xml:"Attrs,xdefault"`,
    export dropped_attrs: uint32 `json:"droppedAttributesCount,omitempty" xml:"DroppedAttrs,xdefault"`,
}

// UnmarshalJSON decodes the OTLP formatted JSON contained in data into r.
export function (s: &Scope).unmarshal_json(data: [byte]) -> Error {
    let decoder = json::new_decoder(bytes_pkg::new_reader(data))
    let (t, mutable err) = decoder.token()
    if err != nil {
        return err
    }
    if t != ('{' as json::Delim) {
        return errors::new("invalid Scope type")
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
            return fmt::errorf("invalid Scope field: %#v", key_iface)
        }
        when key is {
            "name" => {
                err_1 = decoder.decode(&s.name)
            }
            "version" => {
                err_1 = decoder.decode(&s.version)
            }
            "attributes" => {
                err_1 = decoder.decode(&s.attrs)
            }
            "droppedAttributesCount" | "dropped_attributes_count" => {
                err_1 = decoder.decode(&s.dropped_attrs)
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

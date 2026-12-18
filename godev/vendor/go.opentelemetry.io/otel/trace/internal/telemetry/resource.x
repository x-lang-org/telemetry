// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module telemetry

import bytes as bytes_pkg
import encoding.json
import errors
import fmt
import io

// Resource information.
export struct Resource {
    export attrs: [Attr] `json:"attributes,omitempty" xml:"Attrs,xdefault"`,
    export dropped_attrs: uint32 `json:"droppedAttributesCount,omitempty" xml:"DroppedAttrs,xdefault"`,
}

// UnmarshalJSON decodes the OTLP formatted JSON contained in data into r.
export function (r: &Resource).unmarshal_json(data: [byte]) -> Error {
    let decoder = json::new_decoder(bytes_pkg::new_reader(data))
    let (t, mutable err) = decoder.token()
    if err != nil {
        return err
    }
    if t != ('{' as json::Delim) {
        return errors::new("invalid Resource type")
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
            return fmt::errorf("invalid Resource field: %#v", key_iface)
        }
        when key is {
            "attributes" => {
                err_1 = decoder.decode(&r.attrs)
            }
            "droppedAttributesCount" | "dropped_attributes_count" => {
                err_1 = decoder.decode(&r.dropped_attrs)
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

// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module gensupport

import encoding.json
import fmt
import reflect
import strings

// MarshalJSON returns a JSON encoding of schema containing only selected fields.
// A field is selected if any of the following is true:
//   - it has a non-empty value
//   - its field name is present in forceSendFields and it is not a nil pointer or nil interface
//   - its field name is present in nullFields.
//
// The JSON key for each selected field is taken from the field's json: struct tag.
export function marshal_json(schema: any, force_send_fields: [string], null_fields: [string]) -> ([byte], Error) {
    if (force_send_fields.length() == 0) and (null_fields.length() == 0) {
        return json::marshal(schema)
    }
    let mutable must_include = ({string: boolean})::new()
    for f in force_send_fields {
        must_include[f] = true
    }
    let mutable use_null = ({string: boolean})::new()
    let mutable use_null_maps = ({string: {string: boolean}})::new()
    for nf in null_fields {
        let parts = strings::split_n(nf, ".", 2)
        let field = parts[0]
        if parts.length() == 1 {
            use_null[field] = true
        } else {
            if use_null_maps[field] == nil {
                use_null_maps[field] = ({string: boolean})::new()
            }
            use_null_maps[field][parts[1]] = true
        }
    }
    let (data_map, err) = schema_to_map(schema, must_include, use_null, use_null_maps)
    if err != nil {
        return (nil, err)
    }
    return json::marshal(data_map)
}

function schema_to_map(schema: any, must_include: {string: boolean}, use_null: {string: boolean}, use_null_maps: {string: {string: boolean}}) -> ({string: any}, Error) {
    let mutable m = ({string: any})::new()
    let s = reflect::value_of(schema)
    let st = s.type()
    {
        let mutable i = 0
        while i < s.num_field() {
            let json_tag = st.field(i).tag.get("json")
            if json_tag == "" {
                i += 1
                continue
            }
            let (tag, err) = parse_json_tag(json_tag)
            if err != nil {
                return (nil, err)
            }
            if tag.ignore {
                i += 1
                continue
            }
            let v = s.field(i)
            let f = st.field(i)
            if use_null[f.name] {
                if not is_empty_value(v) {
                    return (nil, fmt::errorf("field %q in NullFields has non-empty value", f.name))
                }
                m[tag.api_name] = nil
                i += 1
                continue
            }
            if not include_field(v, f, must_include) {
                i += 1
                continue
            }
            if (f.type.kind() == reflect::MAP) and (use_null_maps[f.name] != nil) {
                let (ms, ok) = try_as<{string: string}>(v.interface())
                if not ok {
                    let (mutable mi, err_1) = init_map_slow(v, f.name, use_null_maps)
                    if err_1 != nil {
                        return (nil, err_1)
                    }
                    m[tag.api_name] = mi
                    i += 1
                    continue
                }
                let mutable mi_1 = ({string: any})::new()
                for (k, v_1) in ms {
                    mi_1[k] = v_1
                }
                for (k_1, _) in use_null_maps[f.name] {
                    mi_1[k_1] = nil
                }
                m[tag.api_name] = mi_1
                i += 1
                continue
            }
            if (f.type.kind() == reflect::MAP) and v.is_nil() {
                m[tag.api_name] = ({string: string})::new()
                i += 1
                continue
            }
            if (f.type.kind() == reflect::SLICE) and v.is_nil() {
                m[tag.api_name] = ([boolean])::with_length(0)
                i += 1
                continue
            }
            if tag.string_format {
                m[tag.api_name] = format_as_string(v, f.type.kind())
            } else {
                m[tag.api_name] = v.interface()
            }
            i += 1
        }
    }
    return (m, nil)
}

// initMapSlow uses reflection to build up a map object. This is slower than
// the default behavior so it should be used only as a fallback.
function init_map_slow(rv: reflect::Value, field_name: string, use_null_maps: {string: {string: boolean}}) -> ({string: any}, Error) {
    let mutable mi = ({string: any})::new()
    let iter = rv.map_range()
    while iter.next() {
        let (k, ok) = try_as<string>(iter.key().interface())
        if not ok {
            return (nil, fmt::errorf("field %q has keys in NullFields but is not a map[string]any", field_name))
        }
        let v = iter.value().interface()
        mi[k] = v
    }
    for (k_1, _) in use_null_maps[field_name] {
        mi[k_1] = nil
    }
    return (mi, nil)
}

// formatAsString returns a string representation of v, dereferencing it first if possible.
function format_as_string(mutable v: reflect::Value, kind: reflect::Kind) -> string {
    if (kind == reflect::PTR) and not v.is_nil() {
        v = v.elem()
    }
    return fmt::sprintf("%v", v.interface())
}

// jsonTag represents a restricted version of the struct tag format used by encoding/json.
// It is used to describe the JSON encoding of fields in a Schema struct.
struct JsonTag {
    api_name: string,
    string_format: boolean,
    ignore: boolean,
}

// parseJSONTag parses a restricted version of the struct tag format used by encoding/json.
// The format of the tag must match that generated by the Schema.writeSchemaStruct method
// in the api generator.
function parse_json_tag(val: string) -> (JsonTag, Error) {
    if val == "-" {
        return (JsonTag { ignore: true }, nil)
    }
    let mutable tag: JsonTag = JsonTag {}
    let i = strings::index(val, ",")
    if (i == -1) or (val[..<i] == "") {
        return (tag, fmt::errorf("malformed json tag: %s", val))
    }
    tag = JsonTag { api_name: val[..<i] }
    when val[i + 1..] is {
        "omitempty" => {
        }
        "omitempty,string" => {
            tag.string_format = true
        }
        _ => {
            return (tag, fmt::errorf("malformed json tag: %s", val))
        }
    }
    return (tag, nil)
}

// Reports whether the struct field "f" with value "v" should be included in JSON output.
function include_field(v: reflect::Value, f: reflect::StructField, must_include: {string: boolean}) -> boolean {
    if (f.type.kind() == reflect::PTR) and v.is_nil() {
        return false
    }
    if (f.type.kind() == reflect::INTERFACE) and v.is_nil() {
        return false
    }
    return must_include[f.name] or not is_empty_value(v)
}

// isEmptyValue reports whether v is the empty value for its type.  This
// implementation is based on that of the encoding/json package, but its
// correctness does not depend on it being identical. What's important is that
// this function return false in situations where v should not be sent as part
// of a PATCH operation.
function is_empty_value(v: reflect::Value) -> boolean {
    when v.kind() is {
        reflect::ARRAY | reflect::MAP | reflect::SLICE | reflect::STRING => {
            return v.len() == 0
        }
        reflect::BOOL => {
            return not v.bool()
        }
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return v.int() == 0
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            return v.uint() == 0
        }
        reflect::FLOAT32 | reflect::FLOAT64 => {
            return v.float() == 0
        }
        reflect::INTERFACE | reflect::PTR => {
            return v.is_nil()
        }
    }
    return false
}

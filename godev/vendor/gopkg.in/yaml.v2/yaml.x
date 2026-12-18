// Package yaml implements YAML support for the Go language.
//
// Source code and other details for the project are available at GitHub:
//
//   https://github.com/go-yaml/yaml
//

module yaml

import errors
import fmt
import io
import reflect
import strings
import sync

// MapSlice encodes and decodes as a YAML map.
// The order of keys is preserved when encoding and decoding.
export type MapSlice = [MapItem]

// MapItem is an item in a MapSlice.
export struct MapItem {
    export key: any `json:"Key" xml:"Key,xdefault"`,
    export value: any `json:"Value" xml:"Value,xdefault"`,
}

// The Unmarshaler interface may be implemented by types to customize their
// behavior when being unmarshaled from a YAML document. The UnmarshalYAML
// method receives a function that may be called to unmarshal the original
// YAML value into a field or variable. It is safe to call the unmarshal
// function parameter more than once if necessary.
export interface Unmarshaler {
    function unmarshal_yaml(unmarshal: (any) -> Error) -> Error
}

// The Marshaler interface may be implemented by types to customize their
// behavior when being marshaled into a YAML document. The returned value
// is marshaled in place of the original value implementing Marshaler.
//
// If an error is returned by MarshalYAML, the marshaling procedure stops
// and returns with the provided error.
export interface Marshaler {
    function marshal_yaml() -> (any, Error)
}

// Unmarshal decodes the first document found within the in byte slice
// and assigns decoded values into the out value.
//
// Maps and pointers (to a struct, string, int, etc) are accepted as out
// values. If an internal pointer within a struct is not initialized,
// the yaml package will initialize it if necessary for unmarshalling
// the provided data. The out parameter must not be nil.
//
// The type of the decoded values should be compatible with the respective
// values in out. If one or more values cannot be decoded due to a type
// mismatches, decoding continues partially until the end of the YAML
// content, and a *yaml.TypeError is returned with details for all
// missed values.
//
// Struct fields are only unmarshalled if they are exported (have an
// upper case first letter), and are unmarshalled using the field name
// lowercased as the default key. Custom keys may be defined via the
// "yaml" name in the field tag: the content preceding the first comma
// is used as the key, and the following comma-separated options are
// used to tweak the marshalling process (see Marshal).
// Conflicting names result in a runtime error.
//
// For example:
//
//     type T struct {
//         F int `yaml:"a,omitempty"`
//         B int
//     }
//     var t T
//     yaml.Unmarshal([]byte("a: 1\nb: 2"), &t)
//
// See the documentation of Marshal for the format of tags and a list of
// supported tag options.
//
export function unmarshal(in: [byte], out: any) -> Error {
    return unmarshal_1(in, out, false)
}

// UnmarshalStrict is like Unmarshal except that any fields that are found
// in the data that do not have corresponding struct members, or mapping
// keys that are duplicates, will result in
// an error.
export function unmarshal_strict(in: [byte], out: any) -> Error {
    return unmarshal_1(in, out, true)
}

// A Decoder reads and decodes YAML values from an input stream.
export struct Decoder {
    strict: boolean,
    parser: &Parser,
}

// NewDecoder returns a new decoder that reads from r.
//
// The decoder introduces its own buffering and may read
// data from r beyond the YAML values requested.
export function new_decoder(r: io::Reader) -> &Decoder {
    return &Decoder { parser: new_parser_from_reader(r) }
}

// SetStrict sets whether strict decoding behaviour is enabled when
// decoding items in the data (see UnmarshalStrict). By default, decoding is not strict.
export function (mutable dec: &Decoder).set_strict(strict: boolean) {
    dec.strict = strict
}

// Decode reads the next YAML-encoded value from its input
// and stores it in the value pointed to by v.
//
// See the documentation for Unmarshal for details about the
// conversion of YAML into a Go value.
export function (dec: &Decoder).decode(v: any) -> Error {
    let mutable err: Error = nil
    function() {
        let d = new_decoder_1(dec.strict)
        defer handle_err(&err)
        let node = dec.parser.parse()
        if node == nil {
            err = io::eof
            return
        }
        let mutable out = reflect::value_of(v)
        if (out.kind() == reflect::PTR) and not out.is_nil() {
            out = out.elem()
        }
        d.unmarshal(node, out)
        if d.terrors.length() > 0 {
            err = &TypeError { errors: d.terrors }
            return
        }
        err = nil
        return
    }()
    return err
}

function unmarshal_1(in: [byte], out: any, strict: boolean) -> Error {
    let mutable err: Error = nil
    function() {
        defer handle_err(&err)
        let d = new_decoder_1(strict)
        let p = new_parser(in)
        defer p.destroy()
        let node = p.parse()
        if node != nil {
            let mutable v = reflect::value_of(out)
            if (v.kind() == reflect::PTR) and not v.is_nil() {
                v = v.elem()
            }
            d.unmarshal(node, v)
        }
        if d.terrors.length() > 0 {
            err = &TypeError { errors: d.terrors }
            return
        }
        err = nil
        return
    }()
    return err
}

// Marshal serializes the value provided into a YAML document. The structure
// of the generated document will reflect the structure of the value itself.
// Maps and pointers (to struct, string, int, etc) are accepted as the in value.
//
// Struct fields are only marshalled if they are exported (have an upper case
// first letter), and are marshalled using the field name lowercased as the
// default key. Custom keys may be defined via the "yaml" name in the field
// tag: the content preceding the first comma is used as the key, and the
// following comma-separated options are used to tweak the marshalling process.
// Conflicting names result in a runtime error.
//
// The field tag format accepted is:
//
//     `(...) yaml:"[<key>][,<flag1>[,<flag2>]]" (...)`
//
// The following flags are currently supported:
//
//     omitempty    Only include the field if it's not set to the zero
//                  value for the type or to empty slices or maps.
//                  Zero valued structs will be omitted if all their public
//                  fields are zero, unless they implement an IsZero
//                  method (see the IsZeroer interface type), in which
//                  case the field will be excluded if IsZero returns true.
//
//     flow         Marshal using a flow style (useful for structs,
//                  sequences and maps).
//
//     inline       Inline the field, which must be a struct or a map,
//                  causing all of its fields or keys to be processed as if
//                  they were part of the outer struct. For maps, keys must
//                  not conflict with the yaml keys of other struct fields.
//
// In addition, if the key is "-", the field is ignored.
//
// For example:
//
//     type T struct {
//         F int `yaml:"a,omitempty"`
//         B int
//     }
//     yaml.Marshal(&T{B: 2}) // Returns "b: 2\n"
//     yaml.Marshal(&T{F: 1}} // Returns "a: 1\nb: 0\n"
//
export function marshal(in: any) -> ([byte], Error) {
    let mutable out: [byte] = nil
    let mutable err: Error = nil
    function() {
        defer handle_err(&err)
        let e = new_encoder_1()
        defer e.destroy()
        e.marshal_doc("", reflect::value_of(in))
        e.finish()
        out = e.out
        return
    }()
    return (out, err)
}

// An Encoder writes YAML values to an output stream.
export struct Encoder {
    encoder: &Encoder_1,
}

// NewEncoder returns a new encoder that writes to w.
// The Encoder should be closed after use to flush all data
// to w.
export function new_encoder(w: io::Writer) -> &Encoder {
    return &Encoder { encoder: new_encoder_with_writer(w) }
}

// Encode writes the YAML encoding of v to the stream.
// If multiple items are encoded to the stream, the
// second and subsequent document will be preceded
// with a "---" document separator, but the first will not.
//
// See the documentation for Marshal for details about the conversion of Go
// values to YAML.
export function (e: &Encoder).encode(v: any) -> Error {
    let mutable err: Error = nil
    function() {
        defer handle_err(&err)
        e.encoder.marshal_doc("", reflect::value_of(v))
        err = nil
        return
    }()
    return err
}

// Close closes the encoder by writing any remaining data.
// It does not write a stream terminating string "...".
export function (e: &Encoder).close() -> Error {
    let mutable err: Error = nil
    function() {
        defer handle_err(&err)
        e.encoder.finish()
        err = nil
        return
    }()
    return err
}

function handle_err(err: &Error) {
    {
        let v = recover()
        if v != nil {
            {
                let (e, ok) = try_as<YamlError>(v)
                if ok {
                    *err = e.err
                } else {
                    panic(v)
                }
            }
        }
    }
}

struct YamlError {
    err: Error,
}

function fail(err: Error) {
    panic(YamlError { err: err })
}

function failf(format: string, args: [any]...) {
    panic(YamlError { err: fmt::errorf("yaml: " + format, args...) })
}

// A TypeError is returned by Unmarshal when one or more fields in
// the YAML document cannot be properly decoded into the requested
// types. When this error is returned, the value is still
// unmarshaled partially.
export struct TypeError {
    export errors: [string] `json:"Errors" xml:"Errors,xdefault"`,
}

export function (e: &TypeError).error() -> string {
    return fmt::sprintf("yaml: unmarshal errors:\n  %s", strings::join(e.errors, "\n  "))
}

// structInfo holds details for the serialization of fields of
// a given struct.
struct StructInfo {
    export fields_map: {string: FieldInfo} `json:"FieldsMap" xml:"FieldsMap,xdefault"`,
    export fields_list: [FieldInfo] `json:"FieldsList" xml:"FieldsList,xdefault"`,
    export inline_map: integer `json:"InlineMap" xml:"InlineMap,xdefault"`,
}

struct FieldInfo {
    export key: string `json:"Key" xml:"Key,xdefault"`,
    export num: integer `json:"Num" xml:"Num,xdefault"`,
    export omit_empty: boolean `json:"OmitEmpty" xml:"OmitEmpty,xdefault"`,
    export flow: boolean `json:"Flow" xml:"Flow,xdefault"`,
    export id: integer `json:"Id" xml:"Id,xdefault"`,
    export inline: [integer] `json:"Inline" xml:"Inline,xdefault"`,
}

let mutable struct_map = ({reflect::Type: &StructInfo})::new()

let mutable field_map_mutex: sync::RWMutex

function get_struct_info(st: reflect::Type) -> (&StructInfo, Error) {
    field_map_mutex.r_lock()
    let (mutable sinfo, mutable found) = struct_map[st]
    field_map_mutex.r_unlock()
    if found {
        return (sinfo, nil)
    }
    let n = st.num_field()
    let mutable fields_map = ({string: FieldInfo})::new()
    let mutable fields_list = ([FieldInfo])::with_capacity(n)
    let mutable inline_map = -1
    {
        let mutable i = 0
        while i != n {
            let field = st.field(i)
            if (field.pkg_path != "") and not field.anonymous {
                i += 1
                continue
            }
            let mutable info = FieldInfo { num: i }
            let mutable tag = field.tag.get("yaml")
            if (tag == "") and (strings::index((field.tag as string), ":") < 0) {
                tag = (field.tag as string)
            }
            if tag == "-" {
                i += 1
                continue
            }
            let mutable inline = false
            let fields = strings::split(tag, ",")
            if fields.length() > 1 {
                for flag in fields[1..] {
                    when flag is {
                        "omitempty" => {
                            info.omit_empty = true
                        }
                        "flow" => {
                            info.flow = true
                        }
                        "inline" => {
                            inline = true
                        }
                        _ => {
                            return (nil, errors::new(fmt::sprintf("Unsupported flag %q in tag %q of type %s", flag, tag, st)))
                        }
                    }
                }
                tag = fields[0]
            }
            if inline {
                when field.type.kind() is {
                    reflect::MAP => {
                        if inline_map >= 0 {
                            return (nil, errors::new("Multiple ,inline maps in struct " + st.string()))
                        }
                        if field.type.key() != reflect::type_of("") {
                            return (nil, errors::new("Option ,inline needs a map with string keys in struct " + st.string()))
                        }
                        inline_map = info.num
                    }
                    reflect::STRUCT => {
                        let (mutable sinfo_1, err) = get_struct_info(field.type)
                        if err != nil {
                            return (nil, err)
                        }
                        for finfo in sinfo_1.fields_list {
                            {
                                let (_, mutable found_1) = fields_map[finfo.key]
                                if found_1 {
                                    let msg = "Duplicated key '" + finfo.key + "' in struct " + st.string()
                                    return (nil, errors::new(msg))
                                }
                            }
                            if finfo.inline == nil {
                                finfo.inline = ([integer]) { i, finfo.num }
                            } else {
                                finfo.inline = ([integer]) { i }.extend(finfo.inline)
                            }
                            finfo.id = fields_list.length()
                            fields_map[finfo.key] = finfo
                            fields_list = fields_list.appending(finfo)
                        }
                    }
                    _ => {
                        return (nil, errors::new("Option ,inline needs a struct value field"))
                    }
                }
                i += 1
                continue
            }
            if tag != "" {
                info.key = tag
            } else {
                info.key = strings::to_lower(field.name)
            }
            {
                (_, found) = fields_map[info.key]
                if found {
                    let msg_1 = "Duplicated key '" + info.key + "' in struct " + st.string()
                    return (nil, errors::new(msg_1))
                }
            }
            info.id = fields_list.length()
            fields_list = fields_list.appending(info)
            fields_map[info.key] = info
            i += 1
        }
    }
    sinfo = &StructInfo { fields_map: fields_map, fields_list: fields_list, inline_map: inline_map }
    field_map_mutex.lock()
    struct_map[st] = sinfo
    field_map_mutex.unlock()
    return (sinfo, nil)
}

// IsZeroer is used to check whether an object is zero to
// determine whether it should be omitted when marshaling
// with the omitempty flag. One notable implementation
// is time.Time.
export interface IsZeroer {
    function is_zero() -> boolean
}

function is_zero(v: reflect::Value) -> boolean {
    let kind = v.kind()
    {
        let (z, ok) = try_as<IsZeroer>(v.interface())
        if ok {
            if ((kind == reflect::PTR) or (kind == reflect::INTERFACE)) and v.is_nil() {
                return true
            }
            return z.is_zero()
        }
    }
    when kind is {
        reflect::STRING => {
            return v.string().length() == 0
        }
        reflect::INTERFACE | reflect::PTR => {
            return v.is_nil()
        }
        reflect::SLICE => {
            return v.len() == 0
        }
        reflect::MAP => {
            return v.len() == 0
        }
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return v.int() == 0
        }
        reflect::FLOAT32 | reflect::FLOAT64 => {
            return v.float() == 0
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            return v.uint() == 0
        }
        reflect::BOOL => {
            return not v.bool()
        }
        reflect::STRUCT => {
            let vt = v.type()
            {
                let mutable i = v.num_field() - 1
                while i >= 0 {
                    if vt.field(i).pkg_path != "" {
                        i -= 1
                        continue
                    }
                    if not is_zero(v.field(i)) {
                        return false
                    }
                    i -= 1
                }
            }
            return true
        }
    }
    return false
}

// FutureLineWrap globally disables line wrapping when encoding long strings.
// This is a temporary and thus deprecated method introduced to faciliate
// migration towards v3, which offers more control of line lengths on
// individual encodings, and has a default matching the behavior introduced
// by this function.
//
// The default formatting of v2 was erroneously changed in v2.3.0 and reverted
// in v2.4.0, at which point this function was introduced to help migration.
export function future_line_wrap() {
    disable_line_wrapping = true
}

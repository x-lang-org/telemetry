module yaml

import encoding
import fmt
import io
import reflect
import regexp
import sort
import strconv
import strings
import time
import unicode.utf8

// jsonNumber is the interface of the encoding/json.Number datatype.
// Repeating the interface here avoids a dependency on encoding/json, and also
// supports other libraries like jsoniter, which use a similar datatype with
// the same interface. Detecting this interface is useful when dealing with
// structures containing json.Number, which is a string under the hood. The
// encoder should prefer the use of Int64(), Float64() and string(), in that
// order, when encoding this type.
interface JsonNumber {
    function float64() -> (float, Error)
    function int64() -> (int64, Error)
    function string() -> string
}

struct Encoder_1 {
    emitter: Yaml_emitter_t,
    event: Yaml_event_t,
    out: [byte],
    flow: boolean,
    done_init: boolean,
}

function new_encoder_1() -> &Encoder_1 {
    let e = &Encoder_1 {}
    yaml_emitter_initialize(&e.emitter)
    yaml_emitter_set_output_string(&e.emitter, &e.out)
    yaml_emitter_set_unicode(&e.emitter, true)
    return e
}

function new_encoder_with_writer(w: io::Writer) -> &Encoder_1 {
    let e = &Encoder_1 {}
    yaml_emitter_initialize(&e.emitter)
    yaml_emitter_set_output_writer(&e.emitter, w)
    yaml_emitter_set_unicode(&e.emitter, true)
    return e
}

function (mutable e: &Encoder_1).init() {
    if e.done_init {
        return
    }
    yaml_stream_start_event_initialize(&e.event, YAML_UTF8_ENCODING)
    e.emit()
    e.done_init = true
}

function (mutable e: &Encoder_1).finish() {
    e.emitter.open_ended = false
    yaml_stream_end_event_initialize(&e.event)
    e.emit()
}

function (e: &Encoder_1).destroy() {
    yaml_emitter_delete(&e.emitter)
}

function (e: &Encoder_1).emit() {
    e.must(yaml_emitter_emit(&e.emitter, &e.event))
}

function (e: &Encoder_1).must(ok: boolean) {
    if not ok {
        let mutable msg = e.emitter.problem
        if msg == "" {
            msg = "unknown problem generating YAML content"
        }
        failf("%s", msg)
    }
}

function (e: &Encoder_1).marshal_doc(tag: string, in: reflect::Value) {
    e.init()
    yaml_document_start_event_initialize(&e.event, nil, nil, true)
    e.emit()
    e.marshal(tag, in)
    yaml_document_end_event_initialize(&e.event, true)
    e.emit()
}

function (e: &Encoder_1).marshal(tag: string, mutable in: reflect::Value) {
    if not in.is_valid() or ((in.kind() == reflect::PTR) and in.is_nil()) {
        e.nilv()
        return
    }
    let iface = in.interface()
    when iface is {
        JsonNumber as m => {
            let (integer_1, mutable err) = m.int64()
            if err == nil {
                in = reflect::value_of(integer_1)
                break
            }
            let (float_1, _tmp) = m.float64()
            err = _tmp
            if err == nil {
                in = reflect::value_of(float_1)
                break
            }
            in = reflect::value_of(m.string())
        }
        time::Time | &time::Time => {
        }
        Marshaler as m => {
            let (v, mutable err_1) = m.marshal_yaml()
            if err_1 != nil {
                fail(err_1)
            }
            if v == nil {
                e.nilv()
                return
            }
            in = reflect::value_of(v)
        }
        encoding::TextMarshaler as m => {
            let (text, mutable err_2) = m.marshal_text()
            if err_2 != nil {
                fail(err_2)
            }
            in = reflect::value_of((text as string))
        }
        nil => {
            e.nilv()
            return
        }
    }
    when in.kind() is {
        reflect::INTERFACE => {
            e.marshal(tag, in.elem())
        }
        reflect::MAP => {
            e.mapv(tag, in)
        }
        reflect::PTR => {
            if in.type() == ptr_time_type {
                e.timev(tag, in.elem())
            } else {
                e.marshal(tag, in.elem())
            }
        }
        reflect::STRUCT => {
            if in.type() == time_type {
                e.timev(tag, in)
            } else {
                e.structv(tag, in)
            }
        }
        reflect::SLICE | reflect::ARRAY => {
            if in.type().elem() == map_item_type {
                e.itemsv(tag, in)
            } else {
                e.slicev(tag, in)
            }
        }
        reflect::STRING => {
            e.stringv(tag, in)
        }
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            if in.type() == duration_type {
                e.stringv(tag, reflect::value_of(assert_as<time::Duration>(iface).string()))
            } else {
                e.intv(tag, in)
            }
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            e.uintv(tag, in)
        }
        reflect::FLOAT32 | reflect::FLOAT64 => {
            e.floatv(tag, in)
        }
        reflect::BOOL => {
            e.boolv(tag, in)
        }
        _ => {
            panic("cannot marshal type: " + in.type().string())
        }
    }
}

function (e: &Encoder_1).mapv(tag: string, in: reflect::Value) {
    e.mappingv(tag, function() {
        let keys = (in.map_keys() as KeyList)
        sort::sort(keys)
        for k in keys {
            e.marshal("", k)
            e.marshal("", in.map_index(k))
        }
    })
}

function (e: &Encoder_1).itemsv(tag: string, in: reflect::Value) {
    e.mappingv(tag, function() {
        let slice = assert_as<[MapItem]>(in.convert(reflect::type_of(([MapItem])::with_length(0))).interface())
        for item in slice {
            e.marshal("", reflect::value_of(item.key))
            e.marshal("", reflect::value_of(item.value))
        }
    })
}

function (mutable e: &Encoder_1).structv(tag: string, in: reflect::Value) {
    let (sinfo, err) = get_struct_info(in.type())
    if err != nil {
        panic(err)
    }
    e.mappingv(tag, function() {
        for info in sinfo.fields_list {
            let mutable value: reflect::Value = reflect::Value {}
            if info.inline == nil {
                value = in.field(info.num)
            } else {
                value = in.field_by_index(info.inline)
            }
            if info.omit_empty and is_zero(value) {
                continue
            }
            e.marshal("", reflect::value_of(info.key))
            e.flow = info.flow
            e.marshal("", value)
        }
        if sinfo.inline_map >= 0 {
            let m = in.field(sinfo.inline_map)
            if m.len() > 0 {
                e.flow = false
                let keys = (m.map_keys() as KeyList)
                sort::sort(keys)
                for k in keys {
                    {
                        let (_, found) = sinfo.fields_map[k.string()]
                        if found {
                            panic(fmt::sprintf("Can't have key %q in inlined map; conflicts with struct field", k.string()))
                        }
                    }
                    e.marshal("", k)
                    e.flow = false
                    e.marshal("", m.map_index(k))
                }
            }
        }
    })
}

function (mutable e: &Encoder_1).mappingv(tag: string, f: () -> unit) {
    let implicit = tag == ""
    let mutable style = YAML_BLOCK_MAPPING_STYLE
    if e.flow {
        e.flow = false
        style = YAML_FLOW_MAPPING_STYLE
    }
    yaml_mapping_start_event_initialize(&e.event, nil, (tag as [byte]), implicit, style)
    e.emit()
    f()
    yaml_mapping_end_event_initialize(&e.event)
    e.emit()
}

function (mutable e: &Encoder_1).slicev(tag: string, in: reflect::Value) {
    let implicit = tag == ""
    let mutable style = YAML_BLOCK_SEQUENCE_STYLE
    if e.flow {
        e.flow = false
        style = YAML_FLOW_SEQUENCE_STYLE
    }
    e.must(yaml_sequence_start_event_initialize(&e.event, nil, (tag as [byte]), implicit, style))
    e.emit()
    let n = in.len()
    {
        let mutable i = 0
        while i < n {
            e.marshal("", in.index(i))
            i += 1
        }
    }
    e.must(yaml_sequence_end_event_initialize(&e.event))
    e.emit()
}

// isBase60 returns whether s is in base 60 notation as defined in YAML 1.1.
//
// The base 60 float notation in YAML 1.1 is a terrible idea and is unsupported
// in YAML 1.2 and by this package, but these should be marshalled quoted for
// the time being for compatibility with other parsers.
function is_base60_float(s: string) -> boolean {
    if s == "" {
        return false
    }
    let c = s[0]
    if not ((c == '+') or (c == '-') or ((c >= '0') and (c <= '9'))) or (strings::index_byte(s, ':') < 0) {
        return false
    }
    return base60float.match_string(s)
}

// From http://yaml.org/type/float.html, except the regular expression there
// is bogus. In practice parsers do not enforce the "\.[0-9_]*" suffix.
let base60float = regexp::must_compile("^[-+]?[0-9][0-9_]*(?::[0-5]?[0-9])+(?:\\.[0-9_]*)?$")

function (e: &Encoder_1).stringv(mutable tag: string, in: reflect::Value) {
    let mutable style: Yaml_scalar_style_t = 0
    let mutable s = in.string()
    let mutable can_use_plain = true
    when {
        not utf8::valid_string(s) => {
            if tag == YAML_BINARY_TAG {
                failf("explicitly tagged !!binary data must be base64-encoded")
            }
            if tag != "" {
                failf("cannot marshal invalid UTF-8 data as %s", short_tag(tag))
            }
            tag = YAML_BINARY_TAG
            s = encode_base64(s)
        }
        (tag == "") => {
            let (rtag, _) = resolve("", s)
            can_use_plain = (rtag == YAML_STR_TAG) and not is_base60_float(s)
        }
    }
    when {
        strings::contains(s, "\n") => {
            style = YAML_LITERAL_SCALAR_STYLE
        }
        can_use_plain => {
            style = YAML_PLAIN_SCALAR_STYLE
        }
        _ => {
            style = YAML_DOUBLE_QUOTED_SCALAR_STYLE
        }
    }
    e.emit_scalar(s, "", tag, style)
}

function (e: &Encoder_1).boolv(tag: string, in: reflect::Value) {
    let mutable s: string = ""
    if in.bool() {
        s = "true"
    } else {
        s = "false"
    }
    e.emit_scalar(s, "", tag, YAML_PLAIN_SCALAR_STYLE)
}

function (e: &Encoder_1).intv(tag: string, in: reflect::Value) {
    let s = strconv::format_int(in.int(), 10)
    e.emit_scalar(s, "", tag, YAML_PLAIN_SCALAR_STYLE)
}

function (e: &Encoder_1).uintv(tag: string, in: reflect::Value) {
    let s = strconv::format_uint(in.uint(), 10)
    e.emit_scalar(s, "", tag, YAML_PLAIN_SCALAR_STYLE)
}

function (e: &Encoder_1).timev(tag: string, in: reflect::Value) {
    let t = assert_as<time::Time>(in.interface())
    let s = t.format(time::RFC3339_NANO)
    e.emit_scalar(s, "", tag, YAML_PLAIN_SCALAR_STYLE)
}

function (e: &Encoder_1).floatv(tag: string, in: reflect::Value) {
    let mutable precision = 64
    if in.kind() == reflect::FLOAT32 {
        precision = 32
    }
    let mutable s = strconv::format_float(in.float(), 'g', -1, precision)
    when s is {
        "+Inf" => {
            s = ".inf"
        }
        "-Inf" => {
            s = "-.inf"
        }
        "NaN" => {
            s = ".nan"
        }
    }
    e.emit_scalar(s, "", tag, YAML_PLAIN_SCALAR_STYLE)
}

function (e: &Encoder_1).nilv() {
    e.emit_scalar("null", "", "", YAML_PLAIN_SCALAR_STYLE)
}

function (e: &Encoder_1).emit_scalar(value: string, anchor: string, tag: string, style: Yaml_scalar_style_t) {
    let implicit = tag == ""
    e.must(yaml_scalar_event_initialize(&e.event, (anchor as [byte]), (tag as [byte]), (value as [byte]), implicit, implicit, style))
    e.emit()
}

module yaml

import encoding
import encoding.base64
import fmt
import io
import math
import reflect
import strconv
import time

const DOCUMENT_NODE = 1 << 0
const MAPPING_NODE = 1 << 1
const SEQUENCE_NODE = 1 << 2
const SCALAR_NODE = 1 << 3
const ALIAS_NODE = 1 << 4

struct Node {
    kind: integer,
    line: integer,
    column: integer,
    tag: string,
    alias: &Node,
    value: string,
    implicit: boolean,
    children: [&Node],
    anchors: {string: &Node},
}

struct Parser {
    parser: Yaml_parser_t,
    event: Yaml_event_t,
    doc: &Node,
    done_init: boolean,
}

function new_parser(mutable b: [byte]) -> &Parser {
    let p = Parser {}
    if not yaml_parser_initialize(&p.parser) {
        panic("failed to initialize YAML emitter")
    }
    if b.length() == 0 {
        b = ([byte]) { '\n' }
    }
    yaml_parser_set_input_string(&p.parser, b)
    return &p
}

function new_parser_from_reader(r: io::Reader) -> &Parser {
    let p = Parser {}
    if not yaml_parser_initialize(&p.parser) {
        panic("failed to initialize YAML emitter")
    }
    yaml_parser_set_input_reader(&p.parser, r)
    return &p
}

function (mutable p: &Parser).init() {
    if p.done_init {
        return
    }
    p.expect(YAML_STREAM_START_EVENT)
    p.done_init = true
}

function (p: &Parser).destroy() {
    if p.event.typ != YAML_NO_EVENT {
        yaml_event_delete(&p.event)
    }
    yaml_parser_delete(&p.parser)
}

// expect consumes an event from the event stream and
// checks that it's of the expected type.
function (mutable p: &Parser).expect(e: Yaml_event_type_t) {
    if p.event.typ == YAML_NO_EVENT {
        if not yaml_parser_parse(&p.parser, &p.event) {
            p.fail()
        }
    }
    if p.event.typ == YAML_STREAM_END_EVENT {
        failf("attempted to go past the end of stream; corrupted value?")
    }
    if p.event.typ != e {
        p.parser.problem = fmt::sprintf("expected %s event but got %s", e, p.event.typ)
        p.fail()
    }
    yaml_event_delete(&p.event)
    p.event.typ = YAML_NO_EVENT
}

// peek peeks at the next event in the event stream,
// puts the results into p.event and returns the event type.
function (p: &Parser).peek() -> Yaml_event_type_t {
    if p.event.typ != YAML_NO_EVENT {
        return p.event.typ
    }
    if not yaml_parser_parse(&p.parser, &p.event) {
        p.fail()
    }
    return p.event.typ
}

function (p: &Parser).fail() {
    let mutable where: string = ""
    let mutable line: integer = 0
    if p.parser.problem_mark.line != 0 {
        line = p.parser.problem_mark.line
        if p.parser.error == YAML_SCANNER_ERROR {
            line += 1
        }
    } else if p.parser.context_mark.line != 0 {
        line = p.parser.context_mark.line
    }
    if line != 0 {
        where = "line " + strconv::itoa(line) + ": "
    }
    let mutable msg: string = ""
    if p.parser.problem.length() > 0 {
        msg = p.parser.problem
    } else {
        msg = "unknown problem parsing YAML content"
    }
    failf("%s%s", where, msg)
}

function (mutable p: &Parser).anchor(n: &Node, anchor: [byte]) {
    if anchor != nil {
        p.doc.anchors[(anchor as string)] = n
    }
}

function (p: &Parser).parse() -> &Node {
    p.init()
    when p.peek() is {
        YAML_SCALAR_EVENT => {
            return p.scalar()
        }
        YAML_ALIAS_EVENT => {
            return p.alias()
        }
        YAML_MAPPING_START_EVENT => {
            return p.mapping()
        }
        YAML_SEQUENCE_START_EVENT => {
            return p.sequence()
        }
        YAML_DOCUMENT_START_EVENT => {
            return p.document()
        }
        YAML_STREAM_END_EVENT => {
            return nil
        }
        _ => {
            panic("attempted to parse unknown event: " + p.event.typ.string())
        }
    }
}

function (p: &Parser).node(kind: integer) -> &Node {
    return &Node { kind: kind, line: p.event.start_mark.line, column: p.event.start_mark.column }
}

function (mutable p: &Parser).document() -> &Node {
    let mutable n = p.node(DOCUMENT_NODE)
    n.anchors = ({string: &Node})::new()
    p.doc = n
    p.expect(YAML_DOCUMENT_START_EVENT)
    n.children = n.children.appending(p.parse())
    p.expect(YAML_DOCUMENT_END_EVENT)
    return n
}

function (p: &Parser).alias() -> &Node {
    let mutable n = p.node(ALIAS_NODE)
    n.value = (p.event.anchor as string)
    n.alias = p.doc.anchors[n.value]
    if n.alias == nil {
        failf("unknown anchor '%s' referenced", n.value)
    }
    p.expect(YAML_ALIAS_EVENT)
    return n
}

function (p: &Parser).scalar() -> &Node {
    let mutable n = p.node(SCALAR_NODE)
    n.value = (p.event.value as string)
    n.tag = (p.event.tag as string)
    n.implicit = p.event.implicit
    p.anchor(n, p.event.anchor)
    p.expect(YAML_SCALAR_EVENT)
    return n
}

function (p: &Parser).sequence() -> &Node {
    let mutable n = p.node(SEQUENCE_NODE)
    p.anchor(n, p.event.anchor)
    p.expect(YAML_SEQUENCE_START_EVENT)
    while p.peek() != YAML_SEQUENCE_END_EVENT {
        n.children = n.children.appending(p.parse())
    }
    p.expect(YAML_SEQUENCE_END_EVENT)
    return n
}

function (p: &Parser).mapping() -> &Node {
    let mutable n = p.node(MAPPING_NODE)
    p.anchor(n, p.event.anchor)
    p.expect(YAML_MAPPING_START_EVENT)
    while p.peek() != YAML_MAPPING_END_EVENT {
        n.children = n.children.appending_all([p.parse(), p.parse()])
    }
    p.expect(YAML_MAPPING_END_EVENT)
    return n
}

struct Decoder_1 {
    doc: &Node,
    aliases: {&Node: boolean},
    map_type: reflect::Type,
    terrors: [string],
    strict: boolean,
    decode_count: integer,
    alias_count: integer,
    alias_depth: integer,
}

let map_item_type = reflect::type_of(MapItem {})
let duration_type = reflect::type_of((0 as time::Duration))
let default_map_type = reflect::type_of(({any: any})::new())
let iface_type = default_map_type.elem()
let time_type = reflect::type_of(time::Time {})
let ptr_time_type = reflect::type_of(&time::Time {})

function new_decoder_1(strict: boolean) -> &Decoder_1 {
    let mutable d = &Decoder_1 { map_type: default_map_type, strict: strict }
    d.aliases = ({&Node: boolean})::new()
    return d
}

function (mutable d: &Decoder_1).terror(n: &Node, mutable tag: string, out: reflect::Value) {
    if n.tag != "" {
        tag = n.tag
    }
    let mutable value = n.value
    if (tag != YAML_SEQ_TAG) and (tag != YAML_MAP_TAG) {
        if value.length() > 10 {
            value = " `" + value[..<7] + "...`"
        } else {
            value = " `" + value + "`"
        }
    }
    d.terrors = d.terrors.appending(fmt::sprintf("line %d: cannot unmarshal %s%s into %s", n.line + 1, short_tag(tag), value, out.type()))
}

function (mutable d: &Decoder_1).call_unmarshaler(n: &Node, u: Unmarshaler) -> boolean {
    let terrlen = d.terrors.length()
    let err_1 = u.unmarshal_yaml(function(v: any) -> Error {
        let mutable err: Error = nil
        function() {
            defer handle_err(&err)
            d.unmarshal(n, reflect::value_of(v))
            if d.terrors.length() > terrlen {
                let issues = d.terrors[terrlen..]
                d.terrors = d.terrors[..<terrlen]
                err = &TypeError { errors: issues }
                return
            }
            err = nil
            return
        }()
        return err
    })
    {
        let (e, ok) = try_as<&TypeError>(err_1)
        if ok {
            d.terrors = d.terrors.extend(e.errors)
            return false
        }
    }
    if err_1 != nil {
        fail(err_1)
    }
    return true
}

// d.prepare initializes and dereferences pointers and calls UnmarshalYAML
// if a value is found to implement it.
// It returns the initialized and dereferenced out value, whether
// unmarshalling was already done by UnmarshalYAML, and if so whether
// its types unmarshalled appropriately.
//
// If n holds a null value, prepare returns before doing anything.
function (d: &Decoder_1).prepare(n: &Node, mutable out: reflect::Value) -> (reflect::Value, boolean, boolean) {
    let mutable good: boolean = false
    _ = good
    if (n.tag == YAML_NULL_TAG) or ((n.kind == SCALAR_NODE) and (n.tag == "") and ((n.value == "null") or (n.value == "~") or ((n.value == "") and n.implicit))) {
        return (out, false, false)
    }
    let mutable again = true
    while again {
        again = false
        if out.kind() == reflect::PTR {
            if out.is_nil() {
                out.set(reflect::new(out.type().elem()))
            }
            out = out.elem()
            again = true
        }
        if out.can_addr() {
            {
                let (u, ok) = try_as<Unmarshaler>(out.addr().interface())
                if ok {
                    good = d.call_unmarshaler(n, u)
                    return (out, true, good)
                }
            }
        }
    }
    return (out, false, false)
}

// 400,000 decode operations is ~500kb of dense object declarations, or
// ~5kb of dense object declarations with 10000% alias expansion
const ALIAS_RATIO_RANGE_LOW = 400000
// 4,000,000 decode operations is ~5MB of dense object declarations, or
// ~4.5MB of dense object declarations with 10% alias expansion
const ALIAS_RATIO_RANGE_HIGH = 4000000
// alias_ratio_range is the range over which we scale allowed alias ratios
const ALIAS_RATIO_RANGE = ((ALIAS_RATIO_RANGE_HIGH - ALIAS_RATIO_RANGE_LOW) as float)

function allowed_alias_ratio(decode_count: integer) -> float {
    when {
        (decode_count <= ALIAS_RATIO_RANGE_LOW) => {
            return 0.99
        }
        (decode_count >= ALIAS_RATIO_RANGE_HIGH) => {
            return 0.10
        }
        _ => {
            return 0.99 - (0.89 * (((decode_count - ALIAS_RATIO_RANGE_LOW) as float) / ALIAS_RATIO_RANGE))
        }
    }
}

function (mutable d: &Decoder_1).unmarshal(n: &Node, mutable out: reflect::Value) -> boolean {
    let mutable good: boolean = false
    _ = good
    d.decode_count += 1
    if d.alias_depth > 0 {
        d.alias_count += 1
    }
    if (d.alias_count > 100) and (d.decode_count > 1000) and (((d.alias_count as float) / (d.decode_count as float)) > allowed_alias_ratio(d.decode_count)) {
        failf("document contains excessive aliasing")
    }
    when n.kind is {
        DOCUMENT_NODE => {
            return d.document(n, out)
        }
        ALIAS_NODE => {
            return d.alias(n, out)
        }
    }
    let (_tmp, unmarshaled, _tmp_1) = d.prepare(n, out)
    out = _tmp
    good = _tmp_1
    if unmarshaled {
        return good
    }
    when n.kind is {
        SCALAR_NODE => {
            good = d.scalar(n, out)
        }
        MAPPING_NODE => {
            good = d.mapping(n, out)
        }
        SEQUENCE_NODE => {
            good = d.sequence(n, out)
        }
        _ => {
            panic("internal error: unknown node kind: " + strconv::itoa(n.kind))
        }
    }
    return good
}

function (mutable d: &Decoder_1).document(n: &Node, out: reflect::Value) -> boolean {
    if n.children.length() == 1 {
        d.doc = n
        d.unmarshal(n.children[0], out)
        return true
    }
    return false
}

function (mutable d: &Decoder_1).alias(n: &Node, out: reflect::Value) -> boolean {
    let mutable good: boolean = false
    _ = good
    if d.aliases[n] {
        failf("anchor '%s' value contains itself", n.value)
    }
    d.aliases[n] = true
    d.alias_depth += 1
    good = d.unmarshal(n.alias, out)
    d.alias_depth -= 1
    d.aliases.remove(n)
    return good
}

let mutable zero_value: reflect::Value

function reset_map(out: reflect::Value) {
    for k in out.map_keys() {
        out.set_map_index(k, zero_value)
    }
}

function (d: &Decoder_1).scalar(n: &Node, out: reflect::Value) -> boolean {
    let mutable tag: string = ""
    let mutable resolved: any = nil
    if (n.tag == "") and not n.implicit {
        tag = YAML_STR_TAG
        resolved = n.value
    } else {
        (tag, resolved) = resolve(n.tag, n.value)
        if tag == YAML_BINARY_TAG {
            let (data, err) = base64::std_encoding.decode_string(assert_as<string>(resolved))
            if err != nil {
                failf("!!binary value contains invalid base64 data")
            }
            resolved = (data as string)
        }
    }
    if resolved == nil {
        if (out.kind() == reflect::MAP) and not out.can_addr() {
            reset_map(out)
        } else {
            out.set(reflect::zero(out.type()))
        }
        return true
    }
    {
        let resolvedv = reflect::value_of(resolved)
        if out.type() == resolvedv.type() {
            out.set(resolvedv)
            return true
        }
    }
    if out.can_addr() {
        let (u, ok) = try_as<encoding::TextUnmarshaler>(out.addr().interface())
        if ok {
            let mutable text: [byte] = nil
            if tag == YAML_BINARY_TAG {
                text = (assert_as<string>(resolved) as [byte])
            } else {
                text = (n.value as [byte])
            }
            let err_1 = u.unmarshal_text(text)
            if err_1 != nil {
                fail(err_1)
            }
            return true
        }
    }
    when out.kind() is {
        reflect::STRING => {
            if tag == YAML_BINARY_TAG {
                out.set_string(assert_as<string>(resolved))
                return true
            }
            if resolved != nil {
                out.set_string(n.value)
                return true
            }
        }
        reflect::INTERFACE => {
            if resolved == nil {
                out.set(reflect::zero(out.type()))
            } else if tag == YAML_TIMESTAMP_TAG {
                out.set(reflect::value_of(n.value))
            } else {
                out.set(reflect::value_of(resolved))
            }
            return true
        }
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            when resolved is {
                integer as resolved_1 => {
                    if not out.overflow_int((resolved_1 as int64)) {
                        out.set_int((resolved_1 as int64))
                        return true
                    }
                }
                int64 as resolved_1 => {
                    if not out.overflow_int(resolved_1) {
                        out.set_int(resolved_1)
                        return true
                    }
                }
                uint64 as resolved_1 => {
                    if (resolved_1 <= math::MAX_INT64) and not out.overflow_int((resolved_1 as int64)) {
                        out.set_int((resolved_1 as int64))
                        return true
                    }
                }
                float as resolved_1 => {
                    if (resolved_1 <= math::MAX_INT64) and not out.overflow_int((resolved_1 as int64)) {
                        out.set_int((resolved_1 as int64))
                        return true
                    }
                }
                string as resolved_1 => {
                    if out.type() == duration_type {
                        let (d_1, err_2) = time::parse_duration(resolved_1)
                        if err_2 == nil {
                            out.set_int((d_1 as int64))
                            return true
                        }
                    }
                }
            }
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            when resolved is {
                integer as resolved_2 => {
                    if (resolved_2 >= 0) and not out.overflow_uint((resolved_2 as uint64)) {
                        out.set_uint((resolved_2 as uint64))
                        return true
                    }
                }
                int64 as resolved_2 => {
                    if (resolved_2 >= 0) and not out.overflow_uint((resolved_2 as uint64)) {
                        out.set_uint((resolved_2 as uint64))
                        return true
                    }
                }
                uint64 as resolved_2 => {
                    if not out.overflow_uint((resolved_2 as uint64)) {
                        out.set_uint((resolved_2 as uint64))
                        return true
                    }
                }
                float as resolved_2 => {
                    if (resolved_2 <= math::MAX_UINT64) and not out.overflow_uint((resolved_2 as uint64)) {
                        out.set_uint((resolved_2 as uint64))
                        return true
                    }
                }
            }
        }
        reflect::BOOL => {
            when resolved is {
                boolean as resolved_3 => {
                    out.set_bool(resolved_3)
                    return true
                }
            }
        }
        reflect::FLOAT32 | reflect::FLOAT64 => {
            when resolved is {
                integer as resolved_4 => {
                    out.set_float((resolved_4 as float))
                    return true
                }
                int64 as resolved_4 => {
                    out.set_float((resolved_4 as float))
                    return true
                }
                uint64 as resolved_4 => {
                    out.set_float((resolved_4 as float))
                    return true
                }
                float as resolved_4 => {
                    out.set_float(resolved_4)
                    return true
                }
            }
        }
        reflect::STRUCT => {
            {
                let resolvedv_1 = reflect::value_of(resolved)
                if out.type() == resolvedv_1.type() {
                    out.set(resolvedv_1)
                    return true
                }
            }
        }
        reflect::PTR => {
            if out.type().elem() == reflect::type_of(resolved) {
                let elem = reflect::new(out.type().elem())
                elem.elem().set(reflect::value_of(resolved))
                out.set(elem)
                return true
            }
        }
    }
    d.terror(n, tag, out)
    return false
}

function settable_value_of(i: any) -> reflect::Value {
    let v = reflect::value_of(i)
    let sv = reflect::new(v.type()).elem()
    sv.set(v)
    return sv
}

function (d: &Decoder_1).sequence(n: &Node, mutable out: reflect::Value) -> boolean {
    let l = n.children.length()
    let mutable iface: reflect::Value = reflect::Value {}
    when out.kind() is {
        reflect::SLICE => {
            out.set(reflect::make_slice(out.type(), l, l))
        }
        reflect::ARRAY => {
            if l != out.len() {
                failf("invalid array: want %d elements but got %d", out.len(), l)
            }
        }
        reflect::INTERFACE => {
            iface = out
            out = settable_value_of(([any])::with_length(l))
        }
        _ => {
            d.terror(n, YAML_SEQ_TAG, out)
            return false
        }
    }
    let et = out.type().elem()
    let mutable j = 0
    {
        let mutable i = 0
        while i < l {
            let e = reflect::new(et).elem()
            {
                let ok = d.unmarshal(n.children[i], e)
                if ok {
                    out.index(j).set(e)
                    j += 1
                }
            }
            i += 1
        }
    }
    if out.kind() != reflect::ARRAY {
        out.set(out.slice(0, j))
    }
    if iface.is_valid() {
        iface.set(out)
    }
    return true
}

function (mutable d: &Decoder_1).mapping(n: &Node, mutable out: reflect::Value) -> boolean {
    when out.kind() is {
        reflect::STRUCT => {
            return d.mapping_struct(n, out)
        }
        reflect::SLICE => {
            return d.mapping_slice(n, out)
        }
        reflect::MAP => {
        }
        reflect::INTERFACE => {
            if d.map_type.kind() == reflect::MAP {
                let iface = out
                out = reflect::make_map(d.map_type)
                iface.set(out)
            } else {
                let slicev = reflect::new(d.map_type).elem()
                if not d.mapping_slice(n, slicev) {
                    return false
                }
                out.set(slicev)
                return true
            }
        }
        _ => {
            d.terror(n, YAML_MAP_TAG, out)
            return false
        }
    }
    let outt = out.type()
    let kt = outt.key()
    let et = outt.elem()
    let map_type = d.map_type
    if (outt.key() == iface_type) and (outt.elem() == iface_type) {
        d.map_type = outt
    }
    if out.is_nil() {
        out.set(reflect::make_map(outt))
    }
    let l = n.children.length()
    {
        let mutable i = 0
        while i < l {
            if is_merge(n.children[i]) {
                d.merge(n.children[i + 1], out)
                i += 2
                continue
            }
            let k = reflect::new(kt).elem()
            if d.unmarshal(n.children[i], k) {
                let mutable kkind = k.kind()
                if kkind == reflect::INTERFACE {
                    kkind = k.elem().kind()
                }
                if (kkind == reflect::MAP) or (kkind == reflect::SLICE) {
                    failf("invalid map key: %#v", k.interface())
                }
                let e = reflect::new(et).elem()
                if d.unmarshal(n.children[i + 1], e) {
                    d.set_map_index(n.children[i + 1], out, k, e)
                }
            }
            i += 2
        }
    }
    d.map_type = map_type
    return true
}

function (mutable d: &Decoder_1).set_map_index(n: &Node, out: reflect::Value, k: reflect::Value, v: reflect::Value) {
    if d.strict and (out.map_index(k) != zero_value) {
        d.terrors = d.terrors.appending(fmt::sprintf("line %d: key %#v already set in map", n.line + 1, k.interface()))
        return
    }
    out.set_map_index(k, v)
}

function (mutable d: &Decoder_1).mapping_slice(n: &Node, out: reflect::Value) -> boolean {
    let outt = out.type()
    if outt.elem() != map_item_type {
        d.terror(n, YAML_MAP_TAG, out)
        return false
    }
    let map_type = d.map_type
    d.map_type = outt
    let mutable slice: [MapItem] = nil
    let l = n.children.length()
    {
        let mutable i = 0
        while i < l {
            if is_merge(n.children[i]) {
                d.merge(n.children[i + 1], out)
                i += 2
                continue
            }
            let item = MapItem {}
            let k = reflect::value_of(&item.key).elem()
            if d.unmarshal(n.children[i], k) {
                let v = reflect::value_of(&item.value).elem()
                if d.unmarshal(n.children[i + 1], v) {
                    slice = slice.appending(item)
                }
            }
            i += 2
        }
    }
    out.set(reflect::value_of(slice))
    d.map_type = map_type
    return true
}

function (mutable d: &Decoder_1).mapping_struct(n: &Node, out: reflect::Value) -> boolean {
    let (sinfo, err) = get_struct_info(out.type())
    if err != nil {
        panic(err)
    }
    let name = settable_value_of("")
    let l = n.children.length()
    let mutable inline_map: reflect::Value = reflect::Value {}
    let mutable elem_type: reflect::Type = nil
    if sinfo.inline_map != -1 {
        inline_map = out.field(sinfo.inline_map)
        inline_map.set(reflect::new(inline_map.type()).elem())
        elem_type = inline_map.type().elem()
    }
    let mutable done_fields: [boolean] = nil
    if d.strict {
        done_fields = ([boolean])::with_length(sinfo.fields_list.length())
    }
    {
        let mutable i = 0
        while i < l {
            let ni = n.children[i]
            if is_merge(ni) {
                d.merge(n.children[i + 1], out)
                i += 2
                continue
            }
            if not d.unmarshal(ni, name) {
                i += 2
                continue
            }
            {
                let (info, ok) = sinfo.fields_map[name.string()]
                if ok {
                    if d.strict {
                        if done_fields[info.id] {
                            d.terrors = d.terrors.appending(fmt::sprintf("line %d: field %s already set in type %s", ni.line + 1, name.string(), out.type()))
                            i += 2
                            continue
                        }
                        done_fields[info.id] = true
                    }
                    let mutable field: reflect::Value = reflect::Value {}
                    if info.inline == nil {
                        field = out.field(info.num)
                    } else {
                        field = out.field_by_index(info.inline)
                    }
                    d.unmarshal(n.children[i + 1], field)
                } else if sinfo.inline_map != -1 {
                    if inline_map.is_nil() {
                        inline_map.set(reflect::make_map(inline_map.type()))
                    }
                    let value = reflect::new(elem_type).elem()
                    d.unmarshal(n.children[i + 1], value)
                    d.set_map_index(n.children[i + 1], inline_map, name, value)
                } else if d.strict {
                    d.terrors = d.terrors.appending(fmt::sprintf("line %d: field %s not found in type %s", ni.line + 1, name.string(), out.type()))
                }
            }
            i += 2
        }
    }
    return true
}

function fail_want_map() {
    failf("map merge requires map or sequence of maps as the value")
}

function (d: &Decoder_1).merge(n: &Node, out: reflect::Value) {
    when n.kind is {
        MAPPING_NODE => {
            d.unmarshal(n, out)
        }
        ALIAS_NODE => {
            if (n.alias != nil) and (n.alias.kind != MAPPING_NODE) {
                fail_want_map()
            }
            d.unmarshal(n, out)
        }
        SEQUENCE_NODE => {
            {
                let mutable i = n.children.length() - 1
                while i >= 0 {
                    let ni = n.children[i]
                    if ni.kind == ALIAS_NODE {
                        if (ni.alias != nil) and (ni.alias.kind != MAPPING_NODE) {
                            fail_want_map()
                        }
                    } else if ni.kind != MAPPING_NODE {
                        fail_want_map()
                    }
                    d.unmarshal(ni, out)
                    i -= 1
                }
            }
        }
        _ => {
            fail_want_map()
        }
    }
}

function is_merge(n: &Node) -> boolean {
    return (n.kind == SCALAR_NODE) and (n.value == "<<") and ((n.implicit == true) or (n.tag == YAML_MERGE_TAG))
}

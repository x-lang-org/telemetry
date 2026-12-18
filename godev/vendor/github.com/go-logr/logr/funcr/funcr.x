/*
Copyright 2021 The logr Authors.

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
*/

// Package funcr implements formatting of structured log messages and
// optionally captures the call site and timestamp.
//
// The simplest way to use it is via its implementation of a
// github.com/go-logr/logr.LogSink with output through an arbitrary
// "write" function.  See New and NewJSON for details.
//
// # Custom LogSinks
//
// For users who need more control, a funcr.Formatter can be embedded inside
// your own custom LogSink implementation. This is useful when the LogSink
// needs to implement additional methods, for example.
//
// # Formatting
//
// This will respect logr.Marshaler, fmt.Stringer, and error interfaces for
// values which are being logged.  When rendering a struct, funcr will use Go's
// standard JSON tags (all except "string").

module funcr

import bytes
import encoding
import encoding.json
import fmt
import path.filepath
import reflect
import runtime
import strconv
import strings
import time
import "github.com/go-logr/logr"

// New returns a logr.Logger which is implemented by an arbitrary function.
export function new(fn: (prefix: string, args: string) -> unit, opts: Options) -> logr::Logger {
    return logr::new(new_sink(fn, new_formatter(opts)))
}

// NewJSON returns a logr.Logger which is implemented by an arbitrary function
// and produces JSON output.
export function new_json(fn: (obj: string) -> unit, opts: Options) -> logr::Logger {
    let fn_wrapper = function(_: string, obj: string) {
        fn(obj)
    }
    return logr::new(new_sink(fn_wrapper, new_formatter_json(opts)))
}

// Underlier exposes access to the underlying logging function. Since
// callers only have a logr.Logger, they have to know which
// implementation is in use, so this interface is less of an
// abstraction and more of a way to test type conversion.
export interface Underlier {
    function get_underlying() -> (prefix: string, args: string) -> unit
}

function new_sink(fn: (prefix: string, args: string) -> unit, formatter: Formatter) -> logr::LogSink {
    let l = &Fnlogger { Formatter: formatter, write: fn }
    l.add_call_depth(1)
    return l
}

// Options carries parameters which influence the way logs are generated.
export struct Options {
    export log_caller: MessageClass `json:"LogCaller" xml:"LogCaller,xdefault"`,
    export log_caller_func: boolean `json:"LogCallerFunc" xml:"LogCallerFunc,xdefault"`,
    export log_timestamp: boolean `json:"LogTimestamp" xml:"LogTimestamp,xdefault"`,
    export timestamp_format: string `json:"TimestampFormat" xml:"TimestampFormat,xdefault"`,
    export log_info_level: &string `json:"LogInfoLevel" xml:"LogInfoLevel,xdefault"`,
    export verbosity: integer `json:"Verbosity" xml:"Verbosity,xdefault"`,
    export render_builtins_hook: (kv_list: [any]) -> [any] `json:"RenderBuiltinsHook" xml:"RenderBuiltinsHook,xdefault"`,
    export render_values_hook: (kv_list: [any]) -> [any] `json:"RenderValuesHook" xml:"RenderValuesHook,xdefault"`,
    export render_args_hook: (kv_list: [any]) -> [any] `json:"RenderArgsHook" xml:"RenderArgsHook,xdefault"`,
    export max_log_depth: integer `json:"MaxLogDepth" xml:"MaxLogDepth,xdefault"`,
}

// MessageClass indicates which category or categories of messages to consider.
export type MessageClass = integer

// None ignores all message classes.
export const NONE: MessageClass = 0
// All considers all message classes.
export const ALL: MessageClass = 1
// Info only considers info messages.
export const INFO: MessageClass = 2
// Error only considers error messages.
export const ERROR: MessageClass = 3

// fnlogger inherits some of its LogSink implementation from Formatter
// and just needs to add some glue code.
struct Fnlogger {
    export Formatter,
    write: (prefix: string, args: string) -> unit,
}

export function (l: Fnlogger).with_name(name: string) -> logr::LogSink {
    l.add_name(name)
    return &l
}

export function (l: Fnlogger).with_values(kv_list: [any]...) -> logr::LogSink {
    l.add_values(kv_list)
    return &l
}

export function (l: Fnlogger).with_call_depth(depth: integer) -> logr::LogSink {
    l.add_call_depth(depth)
    return &l
}

export function (l: Fnlogger).info(level: integer, msg: string, kv_list: [any]...) {
    let (prefix, args) = l.format_info(level, msg, kv_list)
    l.write(prefix, args)
}

export function (l: Fnlogger).error(err: Error, msg: string, kv_list: [any]...) {
    let (prefix, args) = l.format_error(err, msg, kv_list)
    l.write(prefix, args)
}

export function (l: Fnlogger).get_underlying() -> (prefix: string, args: string) -> unit {
    return l.write
}

// Assert conformance to the interfaces.
let _: logr::LogSink = &Fnlogger {}

let _: logr::CallDepthLogSink = &Fnlogger {}

let _: Underlier = &Fnlogger {}

// NewFormatter constructs a Formatter which emits a JSON-like key=value format.
export function new_formatter(opts: Options) -> Formatter {
    return new_formatter_1(opts, OUTPUT_KEY_VALUE)
}

// NewFormatterJSON constructs a Formatter which emits strict JSON.
export function new_formatter_json(opts: Options) -> Formatter {
    return new_formatter_1(opts, OUTPUT_JSON)
}

// Defaults for Options.
const DEFAULT_TIMESTAMP_FORMAT = "2006-01-02 15:04:05.000000"

const DEFAULT_MAX_LOG_DEPTH = 16

function new_formatter_1(mutable opts: Options, outfmt: OutputFormat) -> Formatter {
    if opts.timestamp_format == "" {
        opts.timestamp_format = DEFAULT_TIMESTAMP_FORMAT
    }
    if opts.max_log_depth == 0 {
        opts.max_log_depth = DEFAULT_MAX_LOG_DEPTH
    }
    if opts.log_info_level == nil {
        opts.log_info_level = (function() -> &string { let mutable v: string = ""; return &v })()
        *opts.log_info_level = "level"
    }
    let f = Formatter { output_format: outfmt, prefix: "", values: nil, depth: 0, opts: &opts }
    return f
}

// Formatter is an opaque struct which can be embedded in a LogSink
// implementation. It should be constructed with NewFormatter. Some of
// its methods directly implement logr.LogSink.
export struct Formatter {
    output_format: OutputFormat,
    prefix: string,
    values: [any],
    values_str: string,
    depth: integer,
    opts: &Options,
    group_name: string,
    groups: [GroupDef],
}

// outputFormat indicates which outputFormat to use.
type OutputFormat = integer

// outputKeyValue emits a JSON-like key=value format, but not strict JSON.
const OUTPUT_KEY_VALUE: OutputFormat = 0
// outputJSON emits strict JSON.
const OUTPUT_JSON: OutputFormat = 1

// groupDef represents a saved group.  The values may be empty, but we don't
// know if we need to render the group until the final record is rendered.
struct GroupDef {
    name: string,
    values: string,
}

// PseudoStruct is a list of key-value pairs that gets logged as a struct.
export type PseudoStruct = [any]

// render produces a log line, ready to use.
function (f: Formatter).render(builtins: [any], args: [any]) -> string {
    let buf = bytes::new_buffer(([byte])::with_capacity(1024))
    if f.output_format == OUTPUT_JSON {
        buf.write_byte('{')
    }
    let mutable vals = builtins
    {
        let hook = f.opts.render_builtins_hook
        if hook != nil {
            vals = hook(f.sanitize(vals))
        }
    }
    f.flatten(buf, vals, false)
    let continuing = builtins.length() > 0
    let args_str = function() -> string {
        let buf_1 = bytes::new_buffer(([byte])::with_capacity(1024))
        vals = args
        {
            let hook_1 = f.opts.render_args_hook
            if hook_1 != nil {
                vals = hook_1(f.sanitize(vals))
            }
        }
        f.flatten(buf_1, vals, true)
        return buf_1.string()
    }()
    let mutable body_str = f.render_group(f.group_name, f.values_str, args_str)
    {
        let mutable i = f.groups.length() - 1
        while i >= 0 {
            let grp = &f.groups[i]
            if (grp.values == "") and (body_str == "") {
                i -= 1
                continue
            }
            body_str = f.render_group(grp.name, grp.values, body_str)
            i -= 1
        }
    }
    if body_str != "" {
        if continuing {
            buf.write_byte(f.comma())
        }
        buf.write_string(body_str)
    }
    if f.output_format == OUTPUT_JSON {
        buf.write_byte('}')
    }
    return buf.string()
}

// renderGroup returns a string representation of the named group with rendered
// values and args.  If the name is empty, this will return the values and args,
// joined.  If the name is not empty, this will return a single key-value pair,
// where the value is a grouping of the values and args.  If the values and
// args are both empty, this will return an empty string, even if the name was
// specified.
function (f: Formatter).render_group(name: string, values: string, args: string) -> string {
    let buf = bytes::new_buffer(([byte])::with_capacity(1024))
    let mutable need_closing_brace = false
    if (name != "") and ((values != "") or (args != "")) {
        buf.write_string(f.quoted(name, true))
        buf.write_byte(f.colon())
        buf.write_byte('{')
        need_closing_brace = true
    }
    let mutable continuing = false
    if values != "" {
        buf.write_string(values)
        continuing = true
    }
    if args != "" {
        if continuing {
            buf.write_byte(f.comma())
        }
        buf.write_string(args)
    }
    if need_closing_brace {
        buf.write_byte('}')
    }
    return buf.string()
}

// flatten renders a list of key-value pairs into a buffer.  If escapeKeys is
// true, the keys are assumed to have non-JSON-compatible characters in them
// and must be evaluated for escapes.
//
// This function returns a potentially modified version of kvList, which
// ensures that there is a value for every key (adding a value if needed) and
// that each key is a string (substituting a key if needed).
function (f: Formatter).flatten(buf: &bytes::Buffer, mutable kv_list: [any], escape_keys: boolean) -> [any] {
    if (kv_list.length() % 2) != 0 {
        kv_list = kv_list.appending(NO_VALUE)
    }
    let mutable copied = false
    {
        let mutable i = 0
        while i < kv_list.length() {
            let (mutable k, ok) = try_as<string>(kv_list[i])
            if not ok {
                if not copied {
                    let new_list = ([any])::with_length(kv_list.length())
                    new_list.copy_from(kv_list)
                    kv_list = new_list
                    copied = true
                }
                k = f.non_string_key(kv_list[i])
                kv_list[i] = k
            }
            let v = kv_list[i + 1]
            if i > 0 {
                if f.output_format == OUTPUT_JSON {
                    buf.write_byte(f.comma())
                } else {
                    buf.write_byte(' ')
                }
            }
            buf.write_string(f.quoted(k, escape_keys))
            buf.write_byte(f.colon())
            buf.write_string(f.pretty(v))
            i += 2
        }
    }
    return kv_list
}

function (f: Formatter).quoted(str: string, escape: boolean) -> string {
    if escape {
        return pretty_string(str)
    }
    return "\"" + str + "\""
}

function (f: Formatter).comma() -> byte {
    if f.output_format == OUTPUT_JSON {
        return ','
    }
    return ' '
}

function (f: Formatter).colon() -> byte {
    if f.output_format == OUTPUT_JSON {
        return ':'
    }
    return '='
}

function (f: Formatter).pretty(value: any) -> string {
    return f.pretty_with_flags(value, 0, 0, 0, nil)
}

const FLAG_RAW_STRUCT = 0x1

// TODO: This is not fast. Most of the overhead goes here.
// value: The value to render
// flags: Bitmask of flags (see above)
// depth: The current depth of nested structs, slices, arrays, and maps
// ptrDepth: The current depth of including pointer dereferences
// ptrMap: A map of pointers already seen, to avoid infinite recursion (usually
// nil unless ptrDepth is large)
function (f: Formatter).pretty_with_flags(mutable value: any, flags: uint32, mutable depth: integer, ptr_depth: integer, mutable ptr_map: {uintptr: boolean}) -> string {
    if depth > f.opts.max_log_depth {
        return "\"<max-log-depth-exceeded>\""
    }
    {
        let (mutable v, ok) = try_as<logr::Marshaler>(value)
        if ok {
            value = invoke_marshaler(v)
        }
    }
    when value is {
        fmt::Stringer as v_1 => {
            value = invoke_stringer(v_1)
        }
        Error as v_1 => {
            value = invoke_error(v_1)
        }
    }
    when value is {
        boolean as v_2 => {
            return strconv::format_bool(v_2)
        }
        string as v_2 => {
            return pretty_string(v_2)
        }
        integer as v_2 => {
            return strconv::format_int((v_2 as int64), 10)
        }
        int8 as v_2 => {
            return strconv::format_int((v_2 as int64), 10)
        }
        int16 as v_2 => {
            return strconv::format_int((v_2 as int64), 10)
        }
        int32 as v_2 => {
            return strconv::format_int((v_2 as int64), 10)
        }
        int64 as v_2 => {
            return strconv::format_int((v_2 as int64), 10)
        }
        uint as v_2 => {
            return strconv::format_uint((v_2 as uint64), 10)
        }
        uint8 as v_2 => {
            return strconv::format_uint((v_2 as uint64), 10)
        }
        uint16 as v_2 => {
            return strconv::format_uint((v_2 as uint64), 10)
        }
        uint32 as v_2 => {
            return strconv::format_uint((v_2 as uint64), 10)
        }
        uint64 as v_2 => {
            return strconv::format_uint(v_2, 10)
        }
        uintptr as v_2 => {
            return strconv::format_uint((v_2 as uint64), 10)
        }
        float32 as v_2 => {
            return strconv::format_float((v_2 as float), 'f', -1, 32)
        }
        float as v_2 => {
            return strconv::format_float(v_2, 'f', -1, 64)
        }
        complex32 as v_2 => {
            return "\"" + strconv::format_complex((v_2 as complex64), 'f', -1, 64) + "\""
        }
        complex64 as v_2 => {
            return "\"" + strconv::format_complex(v_2, 'f', -1, 128) + "\""
        }
        PseudoStruct as v_2 => {
            let buf = bytes::new_buffer(([byte])::with_capacity(1024))
            v_2 = f.sanitize(v_2)
            if (flags & FLAG_RAW_STRUCT) == 0 {
                buf.write_byte('{')
            }
            {
                let mutable i = 0
                while i < v_2.length() {
                    if i > 0 {
                        buf.write_byte(f.comma())
                    }
                    let (k, _) = try_as<string>(v_2[i])
                    buf.write_string(pretty_string(k))
                    buf.write_byte(f.colon())
                    buf.write_string(f.pretty_with_flags(v_2[i + 1], 0, depth + 1, ptr_depth + 1, ptr_map))
                    i += 2
                }
            }
            if (flags & FLAG_RAW_STRUCT) == 0 {
                buf.write_byte('}')
            }
            return buf.string()
        }
    }
    let buf_1 = bytes::new_buffer(([byte])::with_capacity(256))
    let t = reflect::type_of(value)
    if t == nil {
        return "null"
    }
    let mutable v_3 = reflect::value_of(value)
    when t.kind() is {
        reflect::BOOL => {
            return strconv::format_bool(v_3.bool())
        }
        reflect::STRING => {
            return pretty_string(v_3.string())
        }
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return strconv::format_int((v_3.int() as int64), 10)
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            return strconv::format_uint((v_3.uint() as uint64), 10)
        }
        reflect::FLOAT32 => {
            return strconv::format_float((v_3.float() as float), 'f', -1, 32)
        }
        reflect::FLOAT64 => {
            return strconv::format_float(v_3.float(), 'f', -1, 64)
        }
        reflect::COMPLEX64 => {
            return "\"" + strconv::format_complex((v_3.complex() as complex64), 'f', -1, 64) + "\""
        }
        reflect::COMPLEX128 => {
            return "\"" + strconv::format_complex(v_3.complex(), 'f', -1, 128) + "\""
        }
        reflect::STRUCT => {
            if (flags & FLAG_RAW_STRUCT) == 0 {
                buf_1.write_byte('{')
            }
            let mutable print_comma = false
            {
                let mutable i_1 = 0
                while i_1 < t.num_field() {
                    let fld = t.field(i_1)
                    if fld.pkg_path != "" {
                        i_1 += 1
                        continue
                    }
                    if not v_3.field(i_1).can_interface() {
                        i_1 += 1
                        continue
                    }
                    let mutable name = ""
                    let mutable omitempty = false
                    {
                        let (tag, found) = fld.tag.lookup("json")
                        if found {
                            if tag == "-" {
                                i_1 += 1
                                continue
                            }
                            {
                                let comma = strings::index(tag, ",")
                                if comma != -1 {
                                    {
                                        let n = tag[..<comma]
                                        if n != "" {
                                            name = n
                                        }
                                    }
                                    let rest = tag[comma..]
                                    if strings::contains(rest, ",omitempty,") or strings::has_suffix(rest, ",omitempty") {
                                        omitempty = true
                                    }
                                } else {
                                    name = tag
                                }
                            }
                        }
                    }
                    if omitempty and is_empty(v_3.field(i_1)) {
                        i_1 += 1
                        continue
                    }
                    if print_comma {
                        buf_1.write_byte(f.comma())
                    }
                    print_comma = true
                    if fld.anonymous and (fld.type.kind() == reflect::STRUCT) and (name == "") {
                        buf_1.write_string(f.pretty_with_flags(v_3.field(i_1).interface(), flags | FLAG_RAW_STRUCT, depth + 1, ptr_depth + 1, ptr_map))
                        i_1 += 1
                        continue
                    }
                    if name == "" {
                        name = fld.name
                    }
                    buf_1.write_string(f.quoted(name, false))
                    buf_1.write_byte(f.colon())
                    buf_1.write_string(f.pretty_with_flags(v_3.field(i_1).interface(), 0, depth + 1, ptr_depth + 1, ptr_map))
                    i_1 += 1
                }
            }
            if (flags & FLAG_RAW_STRUCT) == 0 {
                buf_1.write_byte('}')
            }
            return buf_1.string()
        }
        reflect::SLICE | reflect::ARRAY => {
            if f.output_format == OUTPUT_JSON {
                {
                    let (rm, ok_1) = try_as<json::RawMessage>(value)
                    if ok_1 {
                        if rm.length() > 0 {
                            buf_1.write(rm)
                        } else {
                            buf_1.write_string("null")
                        }
                        return buf_1.string()
                    }
                }
            }
            buf_1.write_byte('[')
            {
                let mutable i_2 = 0
                while i_2 < v_3.len() {
                    if i_2 > 0 {
                        buf_1.write_byte(f.comma())
                    }
                    let e = v_3.index(i_2)
                    buf_1.write_string(f.pretty_with_flags(e.interface(), 0, depth + 1, ptr_depth + 1, ptr_map))
                    i_2 += 1
                }
            }
            buf_1.write_byte(']')
            return buf_1.string()
        }
        reflect::MAP => {
            buf_1.write_byte('{')
            let it = v_3.map_range()
            let mutable i_3 = 0
            while it.next() {
                if i_3 > 0 {
                    buf_1.write_byte(f.comma())
                }
                let mutable keystr = ""
                {
                    let (m, ok_2) = try_as<encoding::TextMarshaler>(it.key().interface())
                    if ok_2 {
                        let (txt, err) = m.marshal_text()
                        if err != nil {
                            keystr = fmt::sprintf("<error-MarshalText: %s>", err.error())
                        } else {
                            keystr = (txt as string)
                        }
                        keystr = pretty_string(keystr)
                    } else {
                        keystr = f.pretty_with_flags(it.key().interface(), 0, 0, ptr_depth, ptr_map)
                        if t.key().kind() != reflect::STRING {
                            keystr = pretty_string(keystr)
                        }
                    }
                }
                buf_1.write_string(keystr)
                buf_1.write_byte(f.colon())
                buf_1.write_string(f.pretty_with_flags(it.value().interface(), 0, depth + 1, ptr_depth + 1, ptr_map))
                i_3 += 1
            }
            buf_1.write_byte('}')
            return buf_1.string()
        }
        reflect::POINTER | reflect::INTERFACE => {
            if v_3.is_nil() {
                return "null"
            }
            if (ptr_map != nil) and ptr_map[(v_3.pointer() as uintptr)] {
                depth = f.opts.max_log_depth + 1
            }
            const MAX_DEPTH_FACTOR = 4
            if (ptr_depth > (f.opts.max_log_depth * MAX_DEPTH_FACTOR)) and (ptr_map == nil) {
                ptr_map = ({uintptr: boolean})::new()
            }
            if ptr_map != nil {
                ptr_map[(v_3.pointer() as (uintptr))] = true
            }
            return f.pretty_with_flags(v_3.elem().interface(), 0, depth, ptr_depth + 1, ptr_map)
        }
    }
    return fmt::sprintf("\"<unhandled-%s>\"", t.kind().string())
}

function pretty_string(s: string) -> string {
    if needs_escape(s) {
        return strconv::quote(s)
    }
    let b = bytes::new_buffer(([byte])::with_capacity(1024))
    b.write_byte('"')
    b.write_string(s)
    b.write_byte('"')
    return b.string()
}

// needsEscape determines whether the input string needs to be escaped or not,
// without doing any allocations.
function needs_escape(s: string) -> boolean {
    for r in s {
        if not strconv::is_print(r) or (r == '\\') or (r == '"') {
            return true
        }
    }
    return false
}

function is_empty(v: reflect::Value) -> boolean {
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
        reflect::COMPLEX64 | reflect::COMPLEX128 => {
            return v.complex() == 0
        }
        reflect::INTERFACE | reflect::POINTER => {
            return v.is_nil()
        }
    }
    return false
}

function invoke_marshaler(m: logr::Marshaler) -> any {
    let mutable ret: any = nil
    function() {
        defer function() {
            {
                let r = recover()
                if r != nil {
                    ret = fmt::sprintf("<panic: %s>", r)
                }
            }
        }()
        ret = m.marshal_log()
        return
    }()
    return ret
}

function invoke_stringer(s: fmt::Stringer) -> string {
    let mutable ret: string = ""
    function() {
        defer function() {
            {
                let r = recover()
                if r != nil {
                    ret = fmt::sprintf("<panic: %s>", r)
                }
            }
        }()
        ret = s.string()
        return
    }()
    return ret
}

function invoke_error(e: Error) -> string {
    let mutable ret: string = ""
    function() {
        defer function() {
            {
                let r = recover()
                if r != nil {
                    ret = fmt::sprintf("<panic: %s>", r)
                }
            }
        }()
        ret = e.error()
        return
    }()
    return ret
}

// Caller represents the original call site for a log line, after considering
// logr.Logger.WithCallDepth and logr.Logger.WithCallStackHelper.  The File and
// Line fields will always be provided, while the Func field is optional.
// Users can set the render hook fields in Options to examine logged key-value
// pairs, one of which will be {"caller", Caller} if the Options.LogCaller
// field is enabled for the given MessageClass.
export struct Caller {
    export file: string `json:"file" xml:"File,xdefault"`,
    export line: integer `json:"line" xml:"Line,xdefault"`,
    export func: string `json:"function,omitempty" xml:"Func,xdefault"`,
}

function (f: Formatter).caller() -> Caller {
    let (pc, file, line, ok) = runtime::caller(f.depth + 2)
    if not ok {
        return Caller { file: "<unknown>", line: 0, func: "" }
    }
    let mutable fn = ""
    if f.opts.log_caller_func {
        {
            let fp = runtime::func_for_pc(pc)
            if fp != nil {
                fn = fp.name()
            }
        }
    }
    return Caller { file: filepath::base(file), line: line, func: fn }
}

const NO_VALUE = "<no-value>"

function (f: Formatter).non_string_key(v: any) -> string {
    return fmt::sprintf("<non-string-key: %s>", f.snippet(v))
}

// snippet produces a short snippet string of an arbitrary value.
function (f: Formatter).snippet(v: any) -> string {
    const SNIP_LEN = 16
    let mutable snip = f.pretty(v)
    if snip.length() > SNIP_LEN {
        snip = snip[..<SNIP_LEN]
    }
    return snip
}

// sanitize ensures that a list of key-value pairs has a value for every key
// (adding a value if needed) and that each key is a string (substituting a key
// if needed).
function (f: Formatter).sanitize(mutable kv_list: [any]) -> [any] {
    if (kv_list.length() % 2) != 0 {
        kv_list = kv_list.appending(NO_VALUE)
    }
    {
        let mutable i = 0
        while i < kv_list.length() {
            let (_, ok) = try_as<string>(kv_list[i])
            if not ok {
                kv_list[i] = f.non_string_key(kv_list[i])
            }
            i += 2
        }
    }
    return kv_list
}

// startGroup opens a new group scope (basically a sub-struct), which locks all
// the current saved values and starts them anew.  This is needed to satisfy
// slog.
function (mutable f: &Formatter).start_group(name: string) {
    if name == "" {
        return
    }
    let n = f.groups.length()
    f.groups = f.groups[..<n].with_max_capacity(n).appending(GroupDef { name: f.group_name, values: f.values_str })
    f.group_name = name
    f.values_str = ""
    f.values = nil
}

// Init configures this Formatter from runtime info, such as the call depth
// imposed by logr itself.
// Note that this receiver is a pointer, so depth can be saved.
export function (mutable f: &Formatter).init(info: logr::RuntimeInfo) {
    f.depth += info.call_depth
}

// Enabled checks whether an info message at the given level should be logged.
export function (f: Formatter).enabled(level: integer) -> boolean {
    return level <= f.opts.verbosity
}

// GetDepth returns the current depth of this Formatter.  This is useful for
// implementations which do their own caller attribution.
export function (f: Formatter).get_depth() -> integer {
    return f.depth
}

// FormatInfo renders an Info log message into strings.  The prefix will be
// empty when no names were set (via AddNames), or when the output is
// configured for JSON.
export function (f: Formatter).format_info(level: integer, msg: string, kv_list: [any]) -> (string, string) {
    let mutable prefix: string = ""
    _ = prefix
    let mutable args = ([any])::with_capacity(64)
    prefix = f.prefix
    if f.output_format == OUTPUT_JSON {
        args = args.appending_all(["logger", prefix])
        prefix = ""
    }
    if f.opts.log_timestamp {
        args = args.appending_all(["ts", time::now().format(f.opts.timestamp_format)])
    }
    {
        let policy = f.opts.log_caller
        if (policy == ALL) or (policy == INFO) {
            args = args.appending_all(["caller", f.caller()])
        }
    }
    {
        let key = *f.opts.log_info_level
        if key != "" {
            args = args.appending_all([key, level])
        }
    }
    args = args.appending_all(["msg", msg])
    return (prefix, f.render(args, kv_list))
}

// FormatError renders an Error log message into strings.  The prefix will be
// empty when no names were set (via AddNames), or when the output is
// configured for JSON.
export function (f: Formatter).format_error(err: Error, msg: string, kv_list: [any]) -> (string, string) {
    let mutable prefix: string = ""
    _ = prefix
    let mutable args = ([any])::with_capacity(64)
    prefix = f.prefix
    if f.output_format == OUTPUT_JSON {
        args = args.appending_all(["logger", prefix])
        prefix = ""
    }
    if f.opts.log_timestamp {
        args = args.appending_all(["ts", time::now().format(f.opts.timestamp_format)])
    }
    {
        let policy = f.opts.log_caller
        if (policy == ALL) or (policy == ERROR) {
            args = args.appending_all(["caller", f.caller()])
        }
    }
    args = args.appending_all(["msg", msg])
    let mutable loggable_err: any = nil
    if err != nil {
        loggable_err = err.error()
    }
    args = args.appending_all(["error", loggable_err])
    return (prefix, f.render(args, kv_list))
}

// AddName appends the specified name.  funcr uses '/' characters to separate
// name elements.  Callers should not pass '/' in the provided name string, but
// this library does not actually enforce that.
export function (mutable f: &Formatter).add_name(name: string) {
    if f.prefix.length() > 0 {
        f.prefix += "/"
    }
    f.prefix += name
}

// AddValues adds key-value pairs to the set of saved values to be logged with
// each log line.
export function (mutable f: &Formatter).add_values(kv_list: [any]) {
    let n = f.values.length()
    f.values = f.values[..<n].with_max_capacity(n).extend(kv_list)
    let mutable vals = f.values
    {
        let hook = f.opts.render_values_hook
        if hook != nil {
            vals = hook(f.sanitize(vals))
        }
    }
    let buf = bytes::new_buffer(([byte])::with_capacity(1024))
    f.flatten(buf, vals, true)
    f.values_str = buf.string()
}

// AddCallDepth increases the number of stack-frames to skip when attributing
// the log line to a file and line.
export function (mutable f: &Formatter).add_call_depth(depth: integer) {
    f.depth += depth
}

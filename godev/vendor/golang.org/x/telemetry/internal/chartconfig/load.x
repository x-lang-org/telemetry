// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module chartconfig

import embed as _
import fmt
import reflect
import sort
import strconv
import strings
import unicode

//x:embed config.txt
let mutable chart_config: [byte]

export function raw() -> [byte] {
    return chart_config
}

// Load loads and parses the current chart config.
export function load() -> ([ChartConfig], Error) {
    return parse(chart_config)
}

// Parse parses ChartConfig records from the provided raw data, returning an
// error if the config has invalid syntax. See the package documentation for a
// description of the record syntax.
//
// Even with correct syntax, the resulting chart config may not meet all the
// requirements described in the package doc. Call [Validate] to check whether
// the config data is coherent.
export function parse(data: [byte]) -> ([ChartConfig], Error) {
    let mutable prefixes: [string] = nil
    let mutable fields = ({string: reflect::StructField})::new()
    {
        let typ = reflect::type_of(ChartConfig {})
        {
            let mutable i = 0
            while i < typ.num_field() {
                let f = typ.field(i)
                let mutable key = strings::to_lower(f.name)
                {
                    let (_, ok) = field_parsers[key]
                    if not ok {
                        panic(fmt::sprintf("no parser for field %q", f.name))
                    }
                }
                prefixes = prefixes.appending("'" + key + ":'")
                fields[key] = f
                i += 1
            }
        }
        sort::strings(prefixes)
    }
    let mutable records: [ChartConfig] = nil
    let mutable in_progress = &ChartConfig {}
    let mutable set = ({string: boolean})::new()
    let flush_record = function() {
        if set.length() > 0 {
            records = records.appending(*in_progress)
        }
        in_progress = &ChartConfig {}
        set = ({string: boolean})::new()
    }
    let mutable accumulated_counter_text: string = ""
    for (line_num, line) in strings::split((data as string), "\n") {
        if line == "---" {
            if accumulated_counter_text != "" {
                return (nil, fmt::errorf("line %d: reached end of record while processing multiline counter field", line_num))
            }
            flush_record()
            continue
        }
        let (mutable text, _, _) = strings::cut(line, "#")
        if accumulated_counter_text == "" {
            {
                let oi = strings::index(text, "{")
                if oi >= 0 {
                    if strings::contains(text[..<oi], "}") {
                        return (nil, fmt::errorf("line %d: invalid line %q: unexpected '}'", line_num, line))
                    }
                    if strings::contains(text[oi + "{".length()..], "{") {
                        return (nil, fmt::errorf("line %d: invalid line %q: unexpected '{'", line_num, line))
                    }
                    if not strings::has_prefix(text, "counter:") {
                        return (nil, fmt::errorf("line %d: invalid line %q: '{' is only allowed to appear within a counter field", line_num, line))
                    }
                    accumulated_counter_text = strings::trim_right_func(text, unicode::is_space)
                    text = ""
                } else if strings::contains(text, "}") {
                    return (nil, fmt::errorf("line %d: invalid line %q: unexpected '}'", line_num, line))
                }
            }
        }
        if accumulated_counter_text != "" {
            if strings::contains(text, "{") {
                return (nil, fmt::errorf("line %d: invalid line %q: '{' is only allowed to appear once within a counter field", line_num, line))
            }
            accumulated_counter_text += strings::trim_space(text)
            {
                let ci = strings::index(accumulated_counter_text, "}")
                if ci >= 0 {
                    if strings::contains(accumulated_counter_text[ci + "}".length()..], "}") {
                        return (nil, fmt::errorf("line %d: invalid line %q: unexpected '}'", line_num, line))
                    }
                    if (ci > 0) and strings::has_suffix(accumulated_counter_text[..<ci], ",") {
                        return (nil, fmt::errorf("line %d: invalid line %q: unexpected '}' after ','", line_num, line))
                    }
                    text = accumulated_counter_text
                    accumulated_counter_text = ""
                } else {
                    continue
                }
            }
        }
        let mutable key_1: string = ""
        for (k, _) in fields {
            let prefix = k + ":"
            if strings::has_prefix(text, prefix) {
                key_1 = k
                text = text[prefix.length()..]
                break
            }
        }
        text = strings::trim_space(text)
        if text == "" {
            continue
        }
        if key_1 == "" {
            return (nil, fmt::errorf("line %d: invalid line %q: lines must be '---', consist only of whitespace/comments, or start with %s", line_num, line, strings::join(prefixes, ", ")))
        }
        let field = fields[key_1]
        let v = reflect::value_of(in_progress).elem().field_by_name(field.name)
        if set[key_1] and (field.type.kind() != reflect::SLICE) {
            return (nil, fmt::errorf("line %d: field %s may not be repeated", line_num, strings::to_lower(field.name)))
        }
        let parser = field_parsers[key_1]
        {
            let err = parser(v, text)
            if err != nil {
                return (nil, fmt::errorf("line %d: field %q: %v", line_num, field.name, err))
            }
        }
        set[key_1] = true
    }
    if accumulated_counter_text != "" {
        return (nil, fmt::errorf("reached end of file while processing multiline counter field"))
    }
    flush_record()
    return (records, nil)
}

// A fieldParser parses the provided input and writes to v, which must be
// addressable.
type FieldParser = (v: reflect::Value, input: string) -> Error

let field_parsers = ({string: FieldParser}) { "title": parse_string, "description": parse_string, "issue": parse_slice(parse_string), "type": parse_string, "program": parse_string, "module": parse_string, "counter": parse_string, "depth": parse_int, "error": parse_float, "version": parse_string }

function parse_string(v: reflect::Value, input: string) -> Error {
    v.set_string(input)
    return nil
}

function parse_int(v: reflect::Value, input: string) -> Error {
    let (i, err) = strconv::parse_int(input, 10, 64)
    if err != nil {
        return fmt::errorf("invalid int value %q", input)
    }
    v.set_int(i)
    return nil
}

function parse_float(v: reflect::Value, input: string) -> Error {
    let (f, err) = strconv::parse_float(input, 64)
    if err != nil {
        return fmt::errorf("invalid float value %q", input)
    }
    v.set_float(f)
    return nil
}

function parse_slice(elem_parser: FieldParser) -> FieldParser {
    return function(v: reflect::Value, input: string) -> Error {
        let mutable elem = reflect::new(v.type().elem()).elem()
        v.set(reflect::append(v, elem))
        elem = v.index(v.len() - 1)
        {
            let err = elem_parser(elem, input)
            if err != nil {
                return err
            }
        }
        return nil
    }
}

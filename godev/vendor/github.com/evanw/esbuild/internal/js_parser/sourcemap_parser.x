module js_parser

import fmt
import sort
import "github.com/evanw/esbuild/internal/ast"
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/js_ast"
import "github.com/evanw/esbuild/internal/logger"
import "github.com/evanw/esbuild/internal/sourcemap"

// Specification: https://sourcemaps.info/spec.html
export function parse_source_map(log: logger::Log, source: logger::Source) -> &sourcemap::SourceMap {
    let (expr, mutable ok) = parse_json(log, source, JSONOptions { error_suffix: " in source map" })
    if not ok {
        return nil
    }
    let (obj, _tmp) = try_as<&js_ast::EObject>(expr.data)
    ok = _tmp
    let tracker = logger::make_line_column_tracker(&source)
    if not ok {
        log.add_error(&tracker, logger::Range { loc: expr.loc }, "Invalid source map")
        return nil
    }
    let mutable sources: [string] = nil
    let mutable sources_content: [sourcemap::SourceContent] = nil
    let mutable names: [string] = nil
    let mutable mappings_raw: [uint16] = nil
    let mutable mappings_start: int32 = 0
    let mutable has_version = false
    for prop in obj.properties {
        let key_range = source.range_of_string(prop.key.loc)
        when helpers::utf16_to_string(assert_as<&js_ast::EString>(prop.key.data).value) is {
            "sections" => {
                log.add_id(logger::MSG_ID_SOURCE_MAP_SECTIONS_IN_SOURCE_MAP, logger::WARNING, &tracker, key_range, "Source maps with \"sections\" are not supported")
                return nil
            }
            "version" => {
                {
                    let (value, mutable ok_1) = try_as<&js_ast::ENumber>(prop.value_or_nil.data)
                    if ok_1 and (value.value == 3) {
                        has_version = true
                    }
                }
            }
            "mappings" => {
                {
                    let (value_1, mutable ok_2) = try_as<&js_ast::EString>(prop.value_or_nil.data)
                    if ok_2 {
                        mappings_raw = value_1.value
                        mappings_start = prop.value_or_nil.loc.start + 1
                    }
                }
            }
            "sources" => {
                {
                    let (value_2, mutable ok_3) = try_as<&js_ast::EArray>(prop.value_or_nil.data)
                    if ok_3 {
                        sources = ([string])::with_length(0)
                        for item in value_2.items {
                            {
                                let (element, mutable ok_4) = try_as<&js_ast::EString>(item.data)
                                if ok_4 {
                                    sources = sources.appending(helpers::utf16_to_string(element.value))
                                } else {
                                    sources = sources.appending("")
                                }
                            }
                        }
                    }
                }
            }
            "sourcesContent" => {
                {
                    let (value_3, mutable ok_5) = try_as<&js_ast::EArray>(prop.value_or_nil.data)
                    if ok_5 {
                        sources_content = ([sourcemap::SourceContent])::with_length(0)
                        for item_1 in value_3.items {
                            {
                                let (element_1, mutable ok_6) = try_as<&js_ast::EString>(item_1.data)
                                if ok_6 {
                                    sources_content = sources_content.appending(sourcemap::SourceContent { value: element_1.value, quoted: source.text_for_range(source.range_of_string(item_1.loc)) })
                                } else {
                                    sources_content = sources_content.appending(sourcemap::SourceContent {})
                                }
                            }
                        }
                    }
                }
            }
            "names" => {
                {
                    let (value_4, mutable ok_7) = try_as<&js_ast::EArray>(prop.value_or_nil.data)
                    if ok_7 {
                        names = ([string])::with_length(0)
                        for item_2 in value_4.items {
                            {
                                let (element_2, mutable ok_8) = try_as<&js_ast::EString>(item_2.data)
                                if ok_8 {
                                    names = names.appending(helpers::utf16_to_string(element_2.value))
                                } else {
                                    names = names.appending("")
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    if not has_version {
        return nil
    }
    if (sources.length() == 0) or (mappings_raw.length() == 0) {
        return nil
    }
    let mutable mappings: MappingArray = nil
    let mappings_len = mappings_raw.length()
    let sources_len = sources.length()
    let names_len = names.length()
    let mutable generated_line: int32 = 0
    let mutable generated_column: int32 = 0
    let mutable source_index: int32 = 0
    let mutable original_line: int32 = 0
    let mutable original_column: int32 = 0
    let mutable original_name: int32 = 0
    let mutable current = 0
    let mutable error_text = ""
    let mutable error_len = 0
    let mutable need_sort = false
    while current < mappings_len {
        if mappings_raw[current] == ';' {
            generated_line += 1
            generated_column = 0
            current += 1
            continue
        }
        let (generated_column_delta, mutable i, mutable ok_9) = sourcemap::decode_vlqutf16(mappings_raw[current..])
        if not ok_9 {
            error_text = "Missing generated column"
            error_len = i
            break
        }
        if generated_column_delta < 0 {
            need_sort = true
        }
        generated_column += generated_column_delta
        if generated_column < 0 {
            error_text = fmt::sprintf("Invalid generated column value: %d", generated_column)
            error_len = i
            break
        }
        current += i
        if current == mappings_len {
            break
        }
        when mappings_raw[current] is {
            ',' => {
                current += 1
                continue
            }
            ';' => {
                continue
            }
        }
        let (source_index_delta, _tmp_1, _tmp_2) = sourcemap::decode_vlqutf16(mappings_raw[current..])
        i = _tmp_1
        ok_9 = _tmp_2
        if not ok_9 {
            error_text = "Missing source index"
            error_len = i
            break
        }
        source_index += source_index_delta
        if (source_index < 0) or (source_index >= (sources_len as int32)) {
            error_text = fmt::sprintf("Invalid source index value: %d", source_index)
            error_len = i
            break
        }
        current += i
        let (original_line_delta, _tmp_3, _tmp_4) = sourcemap::decode_vlqutf16(mappings_raw[current..])
        i = _tmp_3
        ok_9 = _tmp_4
        if not ok_9 {
            error_text = "Missing original line"
            error_len = i
            break
        }
        original_line += original_line_delta
        if original_line < 0 {
            error_text = fmt::sprintf("Invalid original line value: %d", original_line)
            error_len = i
            break
        }
        current += i
        let (original_column_delta, _tmp_5, _tmp_6) = sourcemap::decode_vlqutf16(mappings_raw[current..])
        i = _tmp_5
        ok_9 = _tmp_6
        if not ok_9 {
            error_text = "Missing original column"
            error_len = i
            break
        }
        original_column += original_column_delta
        if original_column < 0 {
            error_text = fmt::sprintf("Invalid original column value: %d", original_column)
            error_len = i
            break
        }
        current += i
        let mutable optional_name: ast::Index32 = ast::Index32 {}
        {
            let (original_name_delta, mutable i_1, mutable ok_10) = sourcemap::decode_vlqutf16(mappings_raw[current..])
            if ok_10 {
                original_name += original_name_delta
                if (original_name < 0) or (original_name >= (names_len as int32)) {
                    error_text = fmt::sprintf("Invalid name index value: %d", original_name)
                    error_len = i_1
                    break
                }
                optional_name = ast::make_index32((original_name as uint32))
                current += i_1
            }
        }
        if current < mappings_len {
            {
                let c = mappings_raw[current]
                if c == ',' {
                    current += 1
                } else if c != ';' {
                    error_text = fmt::sprintf("Invalid character after mapping: %q", helpers::utf16_to_string(mappings_raw[current..<current + 1]))
                    error_len = 1
                    break
                }
            }
        }
        mappings = mappings.appending(sourcemap::Mapping { generated_line: generated_line, generated_column: generated_column, source_index: source_index, original_line: original_line, original_column: original_column, original_name: optional_name })
    }
    if error_text != "" {
        let r = logger::Range { loc: logger::Loc { start: mappings_start + (current as int32) }, len: (error_len as int32) }
        log.add_id(logger::MSG_ID_SOURCE_MAP_INVALID_SOURCE_MAPPINGS, logger::WARNING, &tracker, r, fmt::sprintf("Bad \"mappings\" data in source map at character %d: %s", current, error_text))
        return nil
    }
    if need_sort {
        sort::stable(mappings)
    }
    return &sourcemap::SourceMap { sources: sources, sources_content: sources_content, mappings: mappings, names: names }
}

// This type is just so we can use Go's native sort function
type MappingArray = [sourcemap::Mapping]

export function (a: MappingArray).len() -> integer {
    return a.length()
}

export function (mutable a: MappingArray).swap(i: integer, j: integer) {
    (a[i], a[j]) = (a[j], a[i])
}

export function (a: MappingArray).less(i: integer, j: integer) -> boolean {
    let ai = a[i]
    let aj = a[j]
    return (ai.generated_line < aj.generated_line) or ((ai.generated_line == aj.generated_line) and (ai.generated_column <= aj.generated_column))
}

module resolver

import fmt
import net.url
import path
import regexp
import sort
import strings
import "github.com/evanw/esbuild/internal/config"
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/js_ast"
import "github.com/evanw/esbuild/internal/js_lexer"
import "github.com/evanw/esbuild/internal/js_parser"
import "github.com/evanw/esbuild/internal/logger"

struct PackageJSON {
    name: string,
    main_fields: {string: MainField},
    module_type_data: js_ast::ModuleTypeData,
    browser_map: {string: &string},
    side_effects_map: {string: boolean},
    side_effects_regexps: [&regexp::Regexp],
    side_effects_data: &SideEffectsData,
    imports_map: &PjMap,
    exports_map: &PjMap,
    source: logger::Source,
}

struct MainField {
    rel_path: string,
    key_loc: logger::Loc,
}

type BrowserPathKind = uint8

const ABSOLUTE_PATH_KIND: BrowserPathKind = 0
const PACKAGE_PATH_KIND: BrowserPathKind = 1

function (r: ResolverQuery).check_browser_map(resolve_dir_info: &DirInfo, mutable input_path: string, kind: BrowserPathKind) -> (&string, boolean) {
    let mutable remapped: &string = nil
    _ = remapped
    let mutable ok: boolean = false
    _ = ok
    if r.options.platform != config::PLATFORM_BROWSER {
        return (nil, false)
    }
    if resolve_dir_info.enclosing_browser_scope == nil {
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("No \"browser\" map found in directory %q", resolve_dir_info.abs_path))
        }
        return (nil, false)
    }
    let package_json = resolve_dir_info.enclosing_browser_scope.package_json
    let browser_map = package_json.browser_map
    type ImplicitExtensions = uint8
    const INCLUDE_IMPLICIT_EXTENSIONS: ImplicitExtensions = 0
    const SKIP_IMPLICIT_EXTENSIONS: ImplicitExtensions = 1
    let check_path = function(path_to_check: string, implicit_extensions: ImplicitExtensions) -> boolean {
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("Checking for %q in the \"browser\" map in %q", path_to_check, package_json.source.key_path.text))
        }
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("  Checking for %q", path_to_check))
        }
        (remapped, ok) = browser_map[path_to_check]
        if ok {
            input_path = path_to_check
            return true
        }
        if implicit_extensions == INCLUDE_IMPLICIT_EXTENSIONS {
            for ext in r.options.extension_order {
                let ext_path = path_to_check + ext
                if r.debug_logs != nil {
                    r.debug_logs.add_note(fmt::sprintf("  Checking for %q", ext_path))
                }
                (remapped, ok) = browser_map[ext_path]
                if ok {
                    input_path = ext_path
                    return true
                }
            }
        }
        let mutable index_path = path::join(path_to_check, "index")
        if is_package_path(index_path) and not is_package_path(path_to_check) {
            index_path = "./" + index_path
        }
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("  Checking for %q", index_path))
        }
        (remapped, ok) = browser_map[index_path]
        if ok {
            input_path = index_path
            return true
        }
        if implicit_extensions == INCLUDE_IMPLICIT_EXTENSIONS {
            for ext_1 in r.options.extension_order {
                let ext_path_1 = index_path + ext_1
                if r.debug_logs != nil {
                    r.debug_logs.add_note(fmt::sprintf("  Checking for %q", ext_path_1))
                }
                (remapped, ok) = browser_map[ext_path_1]
                if ok {
                    input_path = ext_path_1
                    return true
                }
            }
        }
        return false
    }
    if kind == ABSOLUTE_PATH_KIND {
        let (rel_path, mutable ok_1) = r.fs.rel(resolve_dir_info.enclosing_browser_scope.abs_path, input_path)
        if not ok_1 {
            return (nil, false)
        }
        input_path = strings::replace_all(rel_path, "\\", "/")
    }
    if input_path == "." {
        return (nil, false)
    }
    if not check_path(input_path, INCLUDE_IMPLICIT_EXTENSIONS) and is_package_path(input_path) {
        when kind is {
            ABSOLUTE_PATH_KIND => {
                check_path("./" + input_path, INCLUDE_IMPLICIT_EXTENSIONS)
            }
            PACKAGE_PATH_KIND => {
                let mutable is_in_same_package = true
                {
                    let mutable info = resolve_dir_info
                    while (info != nil) and (info != resolve_dir_info.enclosing_browser_scope) {
                        if info.is_node_modules {
                            is_in_same_package = false
                            break
                        }
                        info = info.parent
                    }
                }
                if is_in_same_package {
                    let mutable relative_path_prefix = "./"
                    {
                        let (rel_path_1, mutable ok_2) = r.fs.rel(resolve_dir_info.enclosing_browser_scope.abs_path, resolve_dir_info.abs_path)
                        if ok_2 and (rel_path_1 != ".") {
                            relative_path_prefix += strings::replace_all(rel_path_1, "\\", "/") + "/"
                        }
                    }
                    check_path(relative_path_prefix + input_path, SKIP_IMPLICIT_EXTENSIONS)
                }
            }
        }
    }
    if r.debug_logs != nil {
        if ok {
            if remapped == nil {
                r.debug_logs.add_note(fmt::sprintf("Found %q marked as disabled", input_path))
            } else {
                r.debug_logs.add_note(fmt::sprintf("Found %q mapping to %q", input_path, *remapped))
            }
        } else {
            r.debug_logs.add_note(fmt::sprintf("Failed to find %q", input_path))
        }
    }
    return (remapped, ok)
}

function (r: ResolverQuery).parse_package_json(input_path: string) -> &PackageJSON {
    let package_json_path = r.fs.join(input_path, "package.json")
    let (contents, err, original_error) = r.caches.fs_cache.read_file(r.fs, package_json_path)
    if (r.debug_logs != nil) and (original_error != nil) {
        r.debug_logs.add_note(fmt::sprintf("Failed to read file %q: %s", package_json_path, original_error.error()))
    }
    if err != nil {
        r.log.add_error(nil, logger::Range {}, fmt::sprintf("Cannot read file %q: %s", pretty_path(r.fs, logger::Path { text: package_json_path, namespace: "file" }), err.error()))
        return nil
    }
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("The file %q exists", package_json_path))
    }
    let key_path = logger::Path { text: package_json_path, namespace: "file" }
    let json_source = logger::Source { key_path: key_path, pretty_path: pretty_path(r.fs, key_path), contents: contents }
    let tracker = logger::make_line_column_tracker(&json_source)
    let (json, ok) = r.caches.json_cache.parse(r.log, json_source, js_parser::JSONOptions {})
    if not ok {
        return nil
    }
    let mutable package_json = &PackageJSON { source: json_source, main_fields: ({string: MainField})::new() }
    {
        let (name_json, _, ok_1) = get_property(json, "name")
        if ok_1 {
            {
                let (name_value, ok_2) = get_string(name_json)
                if ok_2 {
                    package_json.name = name_value
                }
            }
        }
    }
    {
        let (type_json, type_key_loc, ok_3) = get_property(json, "type")
        if ok_3 {
            {
                let (type_value, ok_4) = get_string(type_json)
                if ok_4 {
                    when type_value is {
                        "commonjs" => {
                            package_json.module_type_data = js_ast::ModuleTypeData { type: js_ast::MODULE_COMMON_JS_PACKAGE_JSON, source: &package_json.source, range: json_source.range_of_string(type_json.loc) }
                        }
                        "module" => {
                            package_json.module_type_data = js_ast::ModuleTypeData { type: js_ast::MODULE_ESM_PACKAGE_JSON, source: &package_json.source, range: json_source.range_of_string(type_json.loc) }
                        }
                        _ => {
                            let mutable notes = ([logger::MsgData]) { logger::MsgData { text: "The \"type\" field must be set to either \"commonjs\" or \"module\"." } }
                            let mutable kind = logger::WARNING
                            if strings::has_suffix(type_value, ".d.ts") {
                                notes[0] = tracker.msg_data(json_source.range_of_string(type_key_loc), "TypeScript type declarations use the \"types\" field, not the \"type\" field:")
                                notes[0].location.suggestion = "\"types\""
                                if helpers::is_inside_node_modules(json_source.key_path.text) {
                                    kind = logger::DEBUG
                                }
                            }
                            r.log.add_id_with_notes(logger::MSG_ID_PACKAGE_JSON_INVALID_TYPE, kind, &tracker, json_source.range_of_string(type_json.loc), fmt::sprintf("%q is not a valid value for the \"type\" field", type_value), notes)
                        }
                    }
                } else {
                    r.log.add_id(logger::MSG_ID_PACKAGE_JSON_INVALID_TYPE, logger::WARNING, &tracker, logger::Range { loc: type_json.loc }, "The value for \"type\" must be a string")
                }
            }
        }
    }
    let mutable main_fields = r.options.main_fields
    if main_fields == nil {
        main_fields = default_main_fields[r.options.platform]
    }
    for field in main_fields {
        {
            let (main_json, main_loc, ok_5) = get_property(json, field)
            if ok_5 {
                {
                    let (main, ok_6) = get_string(main_json)
                    if ok_6 and (main != "") {
                        package_json.main_fields[field] = MainField { key_loc: main_loc, rel_path: main }
                    }
                }
            }
        }
    }
    for field_1 in main_fields_for_failure {
        {
            let (_, ok_7) = package_json.main_fields[field_1]
            if not ok_7 {
                {
                    let (main_json_1, main_loc_1, ok_8) = get_property(json, field_1)
                    if ok_8 {
                        {
                            let (main_1, ok_9) = get_string(main_json_1)
                            if ok_9 and (main_1 != "") {
                                package_json.main_fields[field_1] = MainField { key_loc: main_loc_1, rel_path: main_1 }
                            }
                        }
                    }
                }
            }
        }
    }
    {
        let (browser_json, _, ok_10) = get_property(json, "browser")
        if ok_10 and (r.options.platform == config::PLATFORM_BROWSER) {
            {
                let (browser, ok_11) = try_as<&js_ast::EObject>(browser_json.data)
                if ok_11 {
                    let mutable browser_map = ({string: &string})::new()
                    for prop in browser.properties {
                        {
                            let (key, ok_12) = get_string(prop.key)
                            if ok_12 and (prop.value_or_nil.data != nil) {
                                {
                                    let (value, ok_13) = get_string(prop.value_or_nil)
                                    if ok_13 {
                                        browser_map[key] = &value
                                    } else {
                                        {
                                            let (value_1, ok_14) = get_bool(prop.value_or_nil)
                                            if ok_14 {
                                                if not value_1 {
                                                    browser_map[key] = nil
                                                }
                                            } else {
                                                r.log.add_id(logger::MSG_ID_PACKAGE_JSON_INVALID_BROWSER, logger::WARNING, &tracker, logger::Range { loc: prop.value_or_nil.loc }, "Each \"browser\" mapping must be a string or a boolean")
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    package_json.browser_map = browser_map
                }
            }
        }
    }
    {
        let (side_effects_json, side_effects_loc, ok_15) = get_property(json, "sideEffects")
        if ok_15 {
            when side_effects_json.data is {
                &js_ast::EBoolean as data => {
                    if not data.value {
                        package_json.side_effects_map = ({string: boolean})::new()
                        package_json.side_effects_data = &SideEffectsData { is_side_effects_array_in_json: false, source: &json_source, range: json_source.range_of_string(side_effects_loc) }
                    }
                }
                &js_ast::EArray as data => {
                    package_json.side_effects_map = ({string: boolean})::new()
                    package_json.side_effects_data = &SideEffectsData { is_side_effects_array_in_json: true, source: &json_source, range: json_source.range_of_string(side_effects_loc) }
                    for item_json in data.items {
                        let (item, ok_16) = try_as<&js_ast::EString>(item_json.data)
                        if not ok_16 or (item.value == nil) {
                            r.log.add_id(logger::MSG_ID_PACKAGE_JSON_INVALID_SIDE_EFFECTS, logger::WARNING, &tracker, logger::Range { loc: item_json.loc }, "Expected string in array for \"sideEffects\"")
                            continue
                        }
                        let mutable pattern = helpers::utf16_to_string(item.value)
                        if not strings::contains_rune(pattern, '/') {
                            pattern = "**/" + pattern
                        }
                        let mutable abs_pattern = r.fs.join(input_path, pattern)
                        abs_pattern = strings::replace_all(abs_pattern, "\\", "/")
                        let (re, had_wildcard) = globstar_to_escaped_regexp(abs_pattern)
                        if had_wildcard {
                            package_json.side_effects_regexps = package_json.side_effects_regexps.appending(regexp::must_compile(re))
                            continue
                        }
                        package_json.side_effects_map[abs_pattern] = true
                    }
                }
                _ => {
                    r.log.add_id(logger::MSG_ID_PACKAGE_JSON_INVALID_SIDE_EFFECTS, logger::WARNING, &tracker, logger::Range { loc: side_effects_json.loc }, "The value for \"sideEffects\" must be a boolean or an array")
                }
            }
        }
    }
    {
        let (imports_json, imports_loc, ok_17) = get_property(json, "imports")
        if ok_17 {
            {
                let imports_map = parse_imports_exports_map(json_source, r.log, imports_json, "imports", imports_loc)
                if imports_map != nil {
                    if imports_map.root.kind != PJ_OBJECT {
                        r.log.add_id(logger::MSG_ID_PACKAGE_JSON_INVALID_IMPORTS_OR_EXPORTS, logger::WARNING, &tracker, imports_map.root.first_token, "The value for \"imports\" must be an object")
                    }
                    package_json.imports_map = imports_map
                }
            }
        }
    }
    {
        let (exports_json, exports_loc, ok_18) = get_property(json, "exports")
        if ok_18 {
            {
                let exports_map = parse_imports_exports_map(json_source, r.log, exports_json, "exports", exports_loc)
                if exports_map != nil {
                    package_json.exports_map = exports_map
                }
            }
        }
    }
    return package_json
}

// Reference: https://github.com/fitzgen/glob-to-regexp/blob/2abf65a834259c6504ed3b80e85f893f8cd99127/index.js
function globstar_to_escaped_regexp(glob: string) -> (string, boolean) {
    let sb = strings::Builder {}
    sb.write_byte('^')
    let mutable had_wildcard = false
    let n = glob.length()
    {
        let mutable i = 0
        while i < n {
            let c = glob[i]
            when c is {
                '\\' | '^' | '$' | '.' | '+' | '|' | '(' | ')' | '[' | ']' | '{' | '}' => {
                    sb.write_byte('\\')
                    sb.write_byte(c)
                }
                '?' => {
                    sb.write_byte('.')
                    had_wildcard = true
                }
                '*' => {
                    let mutable prev_char = -1
                    if i > 0 {
                        prev_char = (glob[i - 1] as integer)
                    }
                    let mutable star_count = 1
                    while ((i + 1) < n) and (glob[i + 1] == '*') {
                        star_count += 1
                        i += 1
                    }
                    let mutable next_char = -1
                    if (i + 1) < n {
                        next_char = (glob[i + 1] as integer)
                    }
                    let is_globstar = (star_count > 1) and ((prev_char == '/') or (prev_char == -1)) and ((next_char == '/') or (next_char == -1))
                    if is_globstar {
                        sb.write_string("(?:[^/]*(?:/|$))*")
                        i += 1
                    } else {
                        sb.write_string("[^/]*")
                    }
                    had_wildcard = true
                }
                _ => {
                    sb.write_byte(c)
                }
            }
            i += 1
        }
    }
    sb.write_byte('$')
    return (sb.string(), had_wildcard)
}

// Reference: https://nodejs.org/api/esm.html#esm_resolver_algorithm_specification
struct PjMap {
    root: PjEntry,
    property_key: string,
    property_key_loc: logger::Loc,
}

type PjKind = uint8

const PJ_NULL: PjKind = 0
const PJ_STRING: PjKind = 1
const PJ_ARRAY: PjKind = 2
const PJ_OBJECT: PjKind = 3
const PJ_INVALID: PjKind = 4

struct PjEntry {
    str_data: string,
    arr_data: [PjEntry],
    map_data: [PjMapEntry],
    expansion_keys: ExpansionKeysArray,
    first_token: logger::Range,
    kind: PjKind,
}

struct PjMapEntry {
    key: string,
    value: PjEntry,
    key_range: logger::Range,
}

// This type is just so we can use Go's native sort function
type ExpansionKeysArray = [PjMapEntry]

export function (a: ExpansionKeysArray).len() -> integer {
    return a.length()
}

export function (mutable a: ExpansionKeysArray).swap(i: integer, j: integer) {
    (a[i], a[j]) = (a[j], a[i])
}

export function (a: ExpansionKeysArray).less(i: integer, j: integer) -> boolean {
    let key_a = a[i].key
    let key_b = a[j].key
    let star_a = strings::index_byte(key_a, '*')
    let star_b = strings::index_byte(key_b, '*')
    let mutable base_length_a: integer = 0
    let mutable base_length_b: integer = 0
    if star_a >= 0 {
        base_length_a = star_a
    } else {
        base_length_a = key_a.length()
    }
    if star_b >= 0 {
        base_length_b = star_b
    } else {
        base_length_b = key_b.length()
    }
    if base_length_a > base_length_b {
        return true
    }
    if base_length_b > base_length_a {
        return false
    }
    if star_a < 0 {
        return false
    }
    if star_b < 0 {
        return true
    }
    if key_a.length() > key_b.length() {
        return true
    }
    if key_b.length() > key_a.length() {
        return false
    }
    return false
}

function (entry: PjEntry).value_for_key(key: string) -> (PjEntry, boolean) {
    for item in entry.map_data {
        if item.key == key {
            return (item.value, true)
        }
    }
    return (PjEntry {}, false)
}

function parse_imports_exports_map(source: logger::Source, log: logger::Log, json: js_ast::Expr, property_key: string, property_key_loc: logger::Loc) -> &PjMap {
    let mutable visit: (expr: js_ast::Expr) -> PjEntry = nil
    let tracker = logger::make_line_column_tracker(&source)
    visit = function(expr: js_ast::Expr) -> PjEntry {
        let mutable first_token: logger::Range = logger::Range {}
        when expr.data is {
            &js_ast::ENull => {
                return PjEntry { kind: PJ_NULL, first_token: js_lexer::range_of_identifier(source, expr.loc) }
            }
            &js_ast::EString as e => {
                return PjEntry { kind: PJ_STRING, first_token: source.range_of_string(expr.loc), str_data: helpers::utf16_to_string(e.value) }
            }
            &js_ast::EArray as e => {
                let mutable arr_data = ([PjEntry])::with_length(e.items.length())
                for (i, item) in e.items {
                    arr_data[i] = visit(item)
                }
                return PjEntry { kind: PJ_ARRAY, first_token: logger::Range { loc: expr.loc, len: 1 }, arr_data: arr_data }
            }
            &js_ast::EObject as e => {
                let mutable map_data = ([PjMapEntry])::with_length(e.properties.length())
                let mutable expansion_keys = make(ExpansionKeysArray, 0, e.properties.length())
                let mutable first_token_1 = logger::Range { loc: expr.loc, len: 1 }
                let mutable is_conditional_sugar = false
                for (i_1, property) in e.properties {
                    let (key_str, _) = try_as<&js_ast::EString>(property.key.data)
                    let key = helpers::utf16_to_string(key_str.value)
                    let key_range = source.range_of_string(property.key.loc)
                    let cur_is_conditional_sugar = not strings::has_prefix(key, ".")
                    if i_1 == 0 {
                        is_conditional_sugar = cur_is_conditional_sugar
                    } else if is_conditional_sugar != cur_is_conditional_sugar {
                        let prev_entry = map_data[i_1 - 1]
                        log.add_id_with_notes(logger::MSG_ID_PACKAGE_JSON_INVALID_IMPORTS_OR_EXPORTS, logger::WARNING, &tracker, key_range, "This object cannot contain keys that both start with \".\" and don't start with \".\"", ([logger::MsgData]) { tracker.msg_data(prev_entry.key_range, fmt::sprintf("The key %q is incompatible with the previous key %q:", key, prev_entry.key)) })
                        return PjEntry { kind: PJ_INVALID, first_token: first_token_1 }
                    }
                    let entry = PjMapEntry { key: key, key_range: key_range, value: visit(property.value_or_nil) }
                    if strings::has_suffix(key, "/") or (strings::index_byte(key, '*') >= 0) {
                        expansion_keys = expansion_keys.appending(entry)
                    }
                    map_data[i_1] = entry
                }
                sort::stable(expansion_keys)
                return PjEntry { kind: PJ_OBJECT, first_token: first_token_1, map_data: map_data, expansion_keys: expansion_keys }
            }
            &js_ast::EBoolean => {
                first_token = js_lexer::range_of_identifier(source, expr.loc)
            }
            &js_ast::ENumber => {
                first_token = source.range_of_number(expr.loc)
            }
            _ => {
                first_token.loc = expr.loc
            }
        }
        log.add_id(logger::MSG_ID_PACKAGE_JSON_INVALID_IMPORTS_OR_EXPORTS, logger::WARNING, &tracker, first_token, "This value must be a string, an object, an array, or null")
        return PjEntry { kind: PJ_INVALID, first_token: first_token }
    }
    let root = visit(json)
    if root.kind == PJ_NULL {
        return nil
    }
    return &PjMap { root: root, property_key: property_key, property_key_loc: property_key_loc }
}

function (entry: PjEntry).keys_start_with_dot() -> boolean {
    return (entry.map_data.length() > 0) and strings::has_prefix(entry.map_data[0].key, ".")
}

type PjStatus = uint8

const PJ_STATUS_UNDEFINED: PjStatus = 0
const PJ_STATUS_UNDEFINED_NO_CONDITIONS_MATCH: PjStatus = 1
const PJ_STATUS_NULL: PjStatus = 2
const PJ_STATUS_EXACT: PjStatus = 3
const PJ_STATUS_EXACT_ENDS_WITH_STAR: PjStatus = 4
const PJ_STATUS_INEXACT: PjStatus = 5
const PJ_STATUS_PACKAGE_RESOLVE: PjStatus = 6
// Module specifier is an invalid URL, package name or package subpath specifier.
const PJ_STATUS_INVALID_MODULE_SPECIFIER: PjStatus = 7
// package.json configuration is invalid or contains an invalid configuration.
const PJ_STATUS_INVALID_PACKAGE_CONFIGURATION: PjStatus = 8
// Package exports or imports define a target module for the package that is an invalid type or string target.
const PJ_STATUS_INVALID_PACKAGE_TARGET: PjStatus = 9
// Package exports do not define or permit a target subpath in the package for the given module.
const PJ_STATUS_PACKAGE_PATH_NOT_EXPORTED: PjStatus = 10
// Package imports do not define the specifiespecifier
const PJ_STATUS_PACKAGE_IMPORT_NOT_DEFINED: PjStatus = 11
// The package or module requested does not exist.
const PJ_STATUS_MODULE_NOT_FOUND: PjStatus = 12
const PJ_STATUS_MODULE_NOT_FOUND_MISSING_EXTENSION: PjStatus = 13
// The resolved path corresponds to a directory, which is not a supported target for module imports.
const PJ_STATUS_UNSUPPORTED_DIRECTORY_IMPORT: PjStatus = 14
const PJ_STATUS_UNSUPPORTED_DIRECTORY_IMPORT_MISSING_INDEX: PjStatus = 15

function (status: PjStatus).is_undefined() -> boolean {
    return (status == PJ_STATUS_UNDEFINED) or (status == PJ_STATUS_UNDEFINED_NO_CONDITIONS_MATCH)
}

struct PjDebug {
    invalid_because: string,
    unmatched_conditions: [logger::Span],
    token: logger::Range,
}

function (r: ResolverQuery).esm_handle_post_conditions(resolved: string, status: PjStatus, debug: PjDebug) -> (string, PjStatus, PjDebug) {
    if (status != PJ_STATUS_EXACT) and (status != PJ_STATUS_EXACT_ENDS_WITH_STAR) and (status != PJ_STATUS_INEXACT) {
        return (resolved, status, debug)
    }
    let (resolved_path, err) = url::path_unescape(resolved)
    if err != nil {
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("The path %q contains invalid URL escapes: %s", resolved, err.error()))
        }
        return (resolved, PJ_STATUS_INVALID_MODULE_SPECIFIER, debug)
    }
    let mutable found: string = ""
    if strings::contains(resolved, "%2f") {
        found = "%2f"
    } else if strings::contains(resolved, "%2F") {
        found = "%2F"
    } else if strings::contains(resolved, "%5c") {
        found = "%5c"
    } else if strings::contains(resolved, "%5C") {
        found = "%5C"
    }
    if found != "" {
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("The path %q is not allowed to contain %q", resolved, found))
        }
        return (resolved, PJ_STATUS_INVALID_MODULE_SPECIFIER, debug)
    }
    if strings::has_suffix(resolved_path, "/") or strings::has_suffix(resolved_path, "\\") {
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("The path %q is not allowed to end with a slash", resolved))
        }
        return (resolved, PJ_STATUS_UNSUPPORTED_DIRECTORY_IMPORT, debug)
    }
    return (resolved_path, status, debug)
}

function (r: ResolverQuery).esm_package_imports_resolve(specifier: string, imports: PjEntry, conditions: {string: boolean}) -> (string, PjStatus, PjDebug) {
    if imports.kind != PJ_OBJECT {
        return ("", PJ_STATUS_INVALID_PACKAGE_CONFIGURATION, PjDebug { token: imports.first_token })
    }
    let (resolved, status, debug) = r.esm_package_imports_exports_resolve(specifier, imports, "/", true, conditions)
    if (status != PJ_STATUS_NULL) and (status != PJ_STATUS_UNDEFINED) {
        return (resolved, status, debug)
    }
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("The package import %q is not defined", specifier))
    }
    return (specifier, PJ_STATUS_PACKAGE_IMPORT_NOT_DEFINED, PjDebug { token: imports.first_token })
}

function (r: ResolverQuery).esm_package_exports_resolve(package_url: string, subpath: string, exports: PjEntry, conditions: {string: boolean}) -> (string, PjStatus, PjDebug) {
    if exports.kind == PJ_INVALID {
        if r.debug_logs != nil {
            r.debug_logs.add_note("Invalid package configuration")
        }
        return ("", PJ_STATUS_INVALID_PACKAGE_CONFIGURATION, PjDebug { token: exports.first_token })
    }
    if subpath == "." {
        let mutable main_export = PjEntry { kind: PJ_NULL }
        if (exports.kind == PJ_STRING) or (exports.kind == PJ_ARRAY) or ((exports.kind == PJ_OBJECT) and not exports.keys_start_with_dot()) {
            main_export = exports
        } else if exports.kind == PJ_OBJECT {
            {
                let (dot, ok) = exports.value_for_key(".")
                if ok {
                    if r.debug_logs != nil {
                        r.debug_logs.add_note("Using the entry for \".\"")
                    }
                    main_export = dot
                }
            }
        }
        if main_export.kind != PJ_NULL {
            let (resolved, status, debug) = r.esm_package_target_resolve(package_url, main_export, "", false, false, conditions)
            if (status != PJ_STATUS_NULL) and (status != PJ_STATUS_UNDEFINED) {
                return (resolved, status, debug)
            }
        }
    } else if (exports.kind == PJ_OBJECT) and exports.keys_start_with_dot() {
        let (resolved_1, status_1, debug_1) = r.esm_package_imports_exports_resolve(subpath, exports, package_url, false, conditions)
        if (status_1 != PJ_STATUS_NULL) and (status_1 != PJ_STATUS_UNDEFINED) {
            return (resolved_1, status_1, debug_1)
        }
    }
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("The path %q is not exported", subpath))
    }
    return ("", PJ_STATUS_PACKAGE_PATH_NOT_EXPORTED, PjDebug { token: exports.first_token })
}

function (r: ResolverQuery).esm_package_imports_exports_resolve(match_key: string, match_obj: PjEntry, package_url: string, is_imports: boolean, conditions: {string: boolean}) -> (string, PjStatus, PjDebug) {
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("Checking object path map for %q", match_key))
    }
    if not strings::has_suffix(match_key, "/") and (strings::index_byte(match_key, '*') < 0) {
        {
            let (target, ok) = match_obj.value_for_key(match_key)
            if ok {
                if r.debug_logs != nil {
                    r.debug_logs.add_note(fmt::sprintf("Found exact match for %q", match_key))
                }
                return r.esm_package_target_resolve(package_url, target, "", false, is_imports, conditions)
            }
        }
    }
    for expansion in match_obj.expansion_keys {
        {
            let star = strings::index_byte(expansion.key, '*')
            if star >= 0 {
                let pattern_base = expansion.key[..<star]
                if strings::has_prefix(match_key, pattern_base) {
                    let pattern_trailer = expansion.key[star + 1..]
                    if (pattern_trailer == "") or (strings::has_suffix(match_key, pattern_trailer) and (match_key.length() >= expansion.key.length())) {
                        let target_1 = expansion.value
                        let subpath = match_key[pattern_base.length()..<match_key.length() - pattern_trailer.length()]
                        if r.debug_logs != nil {
                            r.debug_logs.add_note(fmt::sprintf("The key %q matched with %q left over", expansion.key, subpath))
                        }
                        return r.esm_package_target_resolve(package_url, target_1, subpath, true, is_imports, conditions)
                    }
                }
            } else {
                if strings::has_prefix(match_key, expansion.key) {
                    let target_2 = expansion.value
                    let subpath_1 = match_key[expansion.key.length()..]
                    if r.debug_logs != nil {
                        r.debug_logs.add_note(fmt::sprintf("The key %q matched with %q left over", expansion.key, subpath_1))
                    }
                    let (result, mutable status, debug) = r.esm_package_target_resolve(package_url, target_2, subpath_1, false, is_imports, conditions)
                    if (status == PJ_STATUS_EXACT) or (status == PJ_STATUS_EXACT_ENDS_WITH_STAR) {
                        status = PJ_STATUS_INEXACT
                    }
                    return (result, status, debug)
                }
            }
        }
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("The key %q did not match", expansion.key))
        }
    }
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("No keys matched %q", match_key))
    }
    return ("", PJ_STATUS_NULL, PjDebug { token: match_obj.first_token })
}

// If path split on "/" or "\" contains any ".", ".." or "node_modules"
// segments after the first segment, throw an Invalid Package Target error.
function find_invalid_segment(mutable path_1: string) -> string {
    let slash = strings::index_any(path_1, "/\\")
    if slash == -1 {
        return ""
    }
    path_1 = path_1[slash + 1..]
    while path_1 != "" {
        let slash_1 = strings::index_any(path_1, "/\\")
        let mutable segment = path_1
        if slash_1 != -1 {
            segment = path_1[..<slash_1]
            path_1 = path_1[slash_1 + 1..]
        } else {
            path_1 = ""
        }
        if (segment == ".") or (segment == "..") or (segment == "node_modules") {
            return segment
        }
    }
    return ""
}

function (r: ResolverQuery).esm_package_target_resolve(package_url: string, mutable target: PjEntry, subpath: string, pattern: boolean, internal: boolean, conditions: {string: boolean}) -> (string, PjStatus, PjDebug) {
    when target.kind is {
        PJ_STRING => {
            if r.debug_logs != nil {
                r.debug_logs.add_note(fmt::sprintf("Checking path %q against target %q", subpath, target.str_data))
                r.debug_logs.increase_indent()
                defer r.debug_logs.decrease_indent()
            }
            if not pattern and (subpath != "") and not strings::has_suffix(target.str_data, "/") {
                if r.debug_logs != nil {
                    r.debug_logs.add_note(fmt::sprintf("The target %q is invalid because it doesn't end in \"/\"", target.str_data))
                }
                return (target.str_data, PJ_STATUS_INVALID_MODULE_SPECIFIER, PjDebug { token: target.first_token, invalid_because: " because it doesn't end in \"/\"" })
            }
            if not strings::has_prefix(target.str_data, "./") {
                if internal and not strings::has_prefix(target.str_data, "../") and not strings::has_prefix(target.str_data, "/") {
                    if pattern {
                        let result = strings::replace_all(target.str_data, "*", subpath)
                        if r.debug_logs != nil {
                            r.debug_logs.add_note(fmt::sprintf("Substituted %q for \"*\" in %q to get %q", subpath, target.str_data, result))
                        }
                        return (result, PJ_STATUS_PACKAGE_RESOLVE, PjDebug { token: target.first_token })
                    }
                    let result_1 = target.str_data + subpath
                    if r.debug_logs != nil {
                        r.debug_logs.add_note(fmt::sprintf("Joined %q to %q to get %q", target.str_data, subpath, result_1))
                    }
                    return (result_1, PJ_STATUS_PACKAGE_RESOLVE, PjDebug { token: target.first_token })
                }
                if r.debug_logs != nil {
                    r.debug_logs.add_note(fmt::sprintf("The target %q is invalid because it doesn't start with \"./\"", target.str_data))
                }
                return (target.str_data, PJ_STATUS_INVALID_PACKAGE_TARGET, PjDebug { token: target.first_token, invalid_because: " because it doesn't start with \"./\"" })
            }
            {
                let invalid_segment = find_invalid_segment(target.str_data)
                if invalid_segment != "" {
                    if r.debug_logs != nil {
                        r.debug_logs.add_note(fmt::sprintf("The target %q is invalid because it contains invalid segment %q", target.str_data, invalid_segment))
                    }
                    return (target.str_data, PJ_STATUS_INVALID_PACKAGE_TARGET, PjDebug { token: target.first_token, invalid_because: fmt::sprintf(" because it contains invalid segment %q", invalid_segment) })
                }
            }
            let resolved_target = path::join(package_url, target.str_data)
            {
                let invalid_segment_1 = find_invalid_segment(subpath)
                if invalid_segment_1 != "" {
                    if r.debug_logs != nil {
                        r.debug_logs.add_note(fmt::sprintf("The path %q is invalid because it contains invalid segment %q", subpath, invalid_segment_1))
                    }
                    return (subpath, PJ_STATUS_INVALID_MODULE_SPECIFIER, PjDebug { token: target.first_token, invalid_because: fmt::sprintf(" because it contains invalid segment %q", invalid_segment_1) })
                }
            }
            if pattern {
                let result_2 = strings::replace_all(resolved_target, "*", subpath)
                if r.debug_logs != nil {
                    r.debug_logs.add_note(fmt::sprintf("Substituted %q for \"*\" in %q to get %q", subpath, "." + resolved_target, "." + result_2))
                }
                let mutable status = PJ_STATUS_EXACT
                if strings::has_suffix(resolved_target, "*") and (strings::index_byte(resolved_target, '*') == (resolved_target.length() - 1)) {
                    status = PJ_STATUS_EXACT_ENDS_WITH_STAR
                }
                return (result_2, status, PjDebug { token: target.first_token })
            } else {
                let result_3 = path::join(resolved_target, subpath)
                if r.debug_logs != nil {
                    r.debug_logs.add_note(fmt::sprintf("Joined %q to %q to get %q", subpath, "." + resolved_target, "." + result_3))
                }
                return (result_3, PJ_STATUS_EXACT, PjDebug { token: target.first_token })
            }
        }
        PJ_OBJECT => {
            if r.debug_logs != nil {
                let mutable keys = ([string])::with_capacity(conditions.length())
                for (key, _) in conditions {
                    keys = keys.appending(fmt::sprintf("%q", key))
                }
                sort::strings(keys)
                r.debug_logs.add_note(fmt::sprintf("Checking condition map for one of [%s]", strings::join(keys, ", ")))
                r.debug_logs.increase_indent()
                defer r.debug_logs.decrease_indent()
            }
            let mutable did_find_map_entry: boolean = false
            let mutable last_map_entry: PjMapEntry = PjMapEntry {}
            for p in target.map_data {
                if (p.key == "default") or conditions[p.key] {
                    if r.debug_logs != nil {
                        r.debug_logs.add_note(fmt::sprintf("The key %q applies", p.key))
                    }
                    let (resolved, mutable status_1, debug) = r.esm_package_target_resolve(package_url, p.value, subpath, pattern, internal, conditions)
                    if status_1.is_undefined() {
                        did_find_map_entry = true
                        last_map_entry = p
                        continue
                    }
                    return (resolved, status_1, debug)
                }
                if r.debug_logs != nil {
                    r.debug_logs.add_note(fmt::sprintf("The key %q does not apply", p.key))
                }
            }
            if r.debug_logs != nil {
                r.debug_logs.add_note("No keys in the map were applicable")
            }
            if (target.map_data.length() > 0) and not target.keys_start_with_dot() {
                if did_find_map_entry and (last_map_entry.value.kind == PJ_OBJECT) and (last_map_entry.value.map_data.length() > 0) and not last_map_entry.value.keys_start_with_dot() {
                    target = last_map_entry.value
                }
                let mutable keys_1 = ([logger::Span])::with_length(target.map_data.length())
                for (i, p_1) in target.map_data {
                    keys_1[i] = logger::Span { text: p_1.key, range: p_1.key_range }
                }
                return ("", PJ_STATUS_UNDEFINED_NO_CONDITIONS_MATCH, PjDebug { token: target.first_token, unmatched_conditions: keys_1 })
            }
            return ("", PJ_STATUS_UNDEFINED, PjDebug { token: target.first_token })
        }
        PJ_ARRAY => {
            if target.arr_data.length() == 0 {
                if r.debug_logs != nil {
                    r.debug_logs.add_note(fmt::sprintf("The path %q is set to an empty array", subpath))
                }
                return ("", PJ_STATUS_NULL, PjDebug { token: target.first_token })
            }
            if r.debug_logs != nil {
                r.debug_logs.add_note(fmt::sprintf("Checking for %q in an array", subpath))
                r.debug_logs.increase_indent()
                defer r.debug_logs.decrease_indent()
            }
            let mutable last_exception = PJ_STATUS_UNDEFINED
            let mutable last_debug = PjDebug { token: target.first_token }
            for target_value in target.arr_data {
                let (resolved_1, mutable status_2, debug_1) = r.esm_package_target_resolve(package_url, target_value, subpath, pattern, internal, conditions)
                if (status_2 == PJ_STATUS_INVALID_PACKAGE_TARGET) or (status_2 == PJ_STATUS_NULL) {
                    last_exception = status_2
                    last_debug = debug_1
                    continue
                }
                if status_2.is_undefined() {
                    continue
                }
                return (resolved_1, status_2, debug_1)
            }
            return ("", last_exception, last_debug)
        }
        PJ_NULL => {
            if r.debug_logs != nil {
                r.debug_logs.add_note(fmt::sprintf("The path %q is set to null", subpath))
            }
            return ("", PJ_STATUS_NULL, PjDebug { token: target.first_token })
        }
    }
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("Invalid package target for path %q", subpath))
    }
    return ("", PJ_STATUS_INVALID_PACKAGE_TARGET, PjDebug { token: target.first_token })
}

function esm_parse_package_name(package_specifier: string) -> (string, string, boolean) {
    let mutable package_name: string = ""
    _ = package_name
    let mutable package_subpath: string = ""
    _ = package_subpath
    let mutable ok: boolean = false
    _ = ok
    if package_specifier == "" {
        return (package_name, package_subpath, ok)
    }
    let mutable slash = strings::index_byte(package_specifier, '/')
    if not strings::has_prefix(package_specifier, "@") {
        if slash == -1 {
            slash = package_specifier.length()
        }
        package_name = package_specifier[..<slash]
    } else {
        if slash == -1 {
            return (package_name, package_subpath, ok)
        }
        let mutable slash2 = strings::index_byte(package_specifier[slash + 1..], '/')
        if slash2 == -1 {
            slash2 = package_specifier[slash + 1..].length()
        }
        package_name = package_specifier[..<slash + 1 + slash2]
    }
    if strings::has_prefix(package_name, ".") or strings::contains_any(package_name, "\\%") {
        return (package_name, package_subpath, ok)
    }
    package_subpath = "." + package_specifier[package_name.length()..]
    ok = true
    return (package_name, package_subpath, ok)
}

function (r: ResolverQuery).esm_package_exports_reverse_resolve(query: string, root: PjEntry, conditions: {string: boolean}) -> (boolean, string, logger::Range) {
    if (root.kind == PJ_OBJECT) and root.keys_start_with_dot() {
        {
            let (ok, subpath, token) = r.esm_package_imports_exports_reverse_resolve(query, root, conditions)
            if ok {
                return (true, subpath, token)
            }
        }
    }
    return (false, "", logger::Range {})
}

function (r: ResolverQuery).esm_package_imports_exports_reverse_resolve(query: string, match_obj: PjEntry, conditions: {string: boolean}) -> (boolean, string, logger::Range) {
    if not strings::has_suffix(query, "*") {
        for entry in match_obj.map_data {
            {
                let (ok, subpath, token) = r.esm_package_target_reverse_resolve(query, entry.key, entry.value, ESM_REVERSE_EXACT, conditions)
                if ok {
                    return (true, subpath, token)
                }
            }
        }
    }
    for expansion in match_obj.expansion_keys {
        if strings::has_suffix(expansion.key, "*") {
            {
                let (ok_1, subpath_1, token_1) = r.esm_package_target_reverse_resolve(query, expansion.key, expansion.value, ESM_REVERSE_PATTERN, conditions)
                if ok_1 {
                    return (true, subpath_1, token_1)
                }
            }
        }
        {
            let (ok_2, subpath_2, token_2) = r.esm_package_target_reverse_resolve(query, expansion.key, expansion.value, ESM_REVERSE_PREFIX, conditions)
            if ok_2 {
                return (true, subpath_2, token_2)
            }
        }
    }
    return (false, "", logger::Range {})
}

type EsmReverseKind = uint8

const ESM_REVERSE_EXACT: EsmReverseKind = 0
const ESM_REVERSE_PATTERN: EsmReverseKind = 1
const ESM_REVERSE_PREFIX: EsmReverseKind = 2

function (r: ResolverQuery).esm_package_target_reverse_resolve(query: string, key: string, target: PjEntry, kind: EsmReverseKind, conditions: {string: boolean}) -> (boolean, string, logger::Range) {
    when target.kind is {
        PJ_STRING => {
            when kind is {
                ESM_REVERSE_EXACT => {
                    if query == target.str_data {
                        return (true, key, target.first_token)
                    }
                }
                ESM_REVERSE_PREFIX => {
                    if strings::has_prefix(query, target.str_data) {
                        return (true, key + query[target.str_data.length()..], target.first_token)
                    }
                }
                ESM_REVERSE_PATTERN => {
                    let star = strings::index_byte(target.str_data, '*')
                    let key_without_trailing_star = strings::trim_suffix(key, "*")
                    if star == -1 {
                        if query == target.str_data {
                            return (true, key_without_trailing_star, target.first_token)
                        }
                        break
                    }
                    let prefix = target.str_data[0..<star]
                    let suffix = target.str_data[star + 1..]
                    if not strings::contains_rune(suffix, '*') and strings::has_prefix(query, prefix) {
                        {
                            let after_prefix = query[prefix.length()..]
                            if strings::has_suffix(after_prefix, suffix) {
                                let star_data = after_prefix[..<after_prefix.length() - suffix.length()]
                                return (true, key_without_trailing_star + star_data, target.first_token)
                            }
                        }
                    }
                    break
                }
            }
        }
        PJ_OBJECT => {
            for p in target.map_data {
                if (p.key == "default") or conditions[p.key] {
                    {
                        let (ok, subpath, token) = r.esm_package_target_reverse_resolve(query, key, p.value, kind, conditions)
                        if ok {
                            return (true, subpath, token)
                        }
                    }
                }
            }
        }
        PJ_ARRAY => {
            for target_value in target.arr_data {
                {
                    let (ok_1, subpath_1, token_1) = r.esm_package_target_reverse_resolve(query, key, target_value, kind, conditions)
                    if ok_1 {
                        return (true, subpath_1, token_1)
                    }
                }
            }
        }
    }
    return (false, "", logger::Range {})
}

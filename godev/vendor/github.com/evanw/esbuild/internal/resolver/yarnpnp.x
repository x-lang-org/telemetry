module resolver

import fmt
import regexp
import strings
import syscall
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/js_ast"
import "github.com/evanw/esbuild/internal/js_parser"
import "github.com/evanw/esbuild/internal/logger"

struct PnpData {
    fallback_exclusion_list: {string: {string: boolean}},
    fallback_pool: {string: PnpIdentAndReference},
    ignore_pattern_data: &regexp::Regexp,
    invalid_ignore_pattern_data: string,
    package_registry_data: {string: {string: PnpPackage}},
    package_locators_by_locations: {string: PnpPackageLocatorByLocation},
    enable_top_level_fallback: boolean,
    tracker: logger::LineColumnTracker,
    abs_path: string,
    abs_dir_path: string,
}

// This is called both a "locator" and a "dependency target" in the specification.
// When it's used as a dependency target, it can only be in one of three states:
//
//  1. A reference, to link with the dependency name
//     In this case ident is "".
//
//  2. An aliased package
//     In this case neither ident nor reference are "".
//
//  3. A missing peer dependency
//     In this case ident and reference are "".
struct PnpIdentAndReference {
    ident: string,
    reference: string,
    span: logger::Range,
}

struct PnpPackage {
    package_dependencies: {string: PnpIdentAndReference},
    package_location: string,
    package_dependencies_range: logger::Range,
    discard_from_lookup: boolean,
}

struct PnpPackageLocatorByLocation {
    locator: PnpIdentAndReference,
    discard_from_lookup: boolean,
}

function parse_bare_identifier(specifier: string) -> (string, string, boolean) {
    let mutable ident: string = ""
    _ = ident
    let mutable module_path: string = ""
    _ = module_path
    let mutable ok: boolean = false
    _ = ok
    let slash = strings::index_byte(specifier, '/')
    if strings::has_prefix(specifier, "@") {
        if slash == -1 {
            return (ident, module_path, ok)
        }
        {
            let slash2 = strings::index_byte(specifier[slash + 1..], '/')
            if slash2 != -1 {
                ident = specifier[..<slash + 1 + slash2]
            } else {
                ident = specifier
            }
        }
    } else {
        if slash != -1 {
            ident = specifier[..<slash]
        } else {
            ident = specifier
        }
    }
    module_path = specifier[ident.length()..]
    ok = true
    return (ident, module_path, ok)
}

type PnpStatus = uint8

const PNP_ERROR_GENERIC: PnpStatus = 0
const PNP_ERROR_DEPENDENCY_NOT_FOUND: PnpStatus = 1
const PNP_ERROR_UNFULFILLED_PEER_DEPENDENCY: PnpStatus = 2
const PNP_SUCCESS: PnpStatus = 3
const PNP_SKIPPED: PnpStatus = 4

function (status: PnpStatus).is_error() -> boolean {
    return status < PNP_SUCCESS
}

struct PnpResult {
    status: PnpStatus,
    pkg_dir_path: string,
    pkg_ident: string,
    pkg_subpath: string,
    error_ident: string,
    error_range: logger::Range,
}

// Note: If this returns successfully then the node module resolution algorithm
// (i.e. NM_RESOLVE in the Yarn PnP specification) is always run afterward
function (r: ResolverQuery).resolve_to_unqualified(specifier: string, parent_url: string, manifest: &PnpData) -> PnpResult {
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("Using Yarn PnP manifest from %q", manifest.abs_path))
        r.debug_logs.add_note(fmt::sprintf("  Resolving %q in %q", specifier, parent_url))
    }
    let (ident, module_path, mutable ok) = parse_bare_identifier(specifier)
    if not ok {
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("  Failed to parse specifier %q into a bare identifier", specifier))
        }
        return PnpResult { status: PNP_ERROR_GENERIC }
    }
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("  Parsed bare identifier %q and module path %q", ident, module_path))
    }
    let (parent_locator, _tmp) = r.find_locator(manifest, parent_url)
    ok = _tmp
    if not ok {
        return PnpResult { status: PNP_SKIPPED }
    }
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("  Found parent locator: [%s, %s]", quote_or_null_if_empty(parent_locator.ident), quote_or_null_if_empty(parent_locator.reference)))
    }
    let (parent_pkg, _tmp_1) = r.get_package(manifest, parent_locator.ident, parent_locator.reference)
    ok = _tmp_1
    if not ok {
        return PnpResult { status: PNP_ERROR_GENERIC }
    }
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("  Found parent package at %q", parent_pkg.package_location))
    }
    let (mutable reference_or_alias, _tmp_2) = parent_pkg.package_dependencies[ident]
    ok = _tmp_2
    if not ok or (reference_or_alias.reference == "") {
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("  Failed to find %q in \"packageDependencies\" of parent package", ident))
        }
        if manifest.enable_top_level_fallback {
            if r.debug_logs != nil {
                r.debug_logs.add_note("  Searching for a fallback because \"enableTopLevelFallback\" is true")
            }
            {
                let (set, _) = manifest.fallback_exclusion_list[parent_locator.ident]
                if not set[parent_locator.reference] {
                    let (fallback, _) = r.resolve_via_fallback(manifest, ident)
                    if fallback.reference != "" {
                        reference_or_alias = fallback
                        ok = true
                    }
                } else if r.debug_logs != nil {
                    r.debug_logs.add_note(fmt::sprintf("    Stopping because [%s, %s] is in \"fallbackExclusionList\"", quote_or_null_if_empty(parent_locator.ident), quote_or_null_if_empty(parent_locator.reference)))
                }
            }
        }
    }
    if not ok {
        return PnpResult { status: PNP_ERROR_DEPENDENCY_NOT_FOUND, error_ident: ident, error_range: parent_pkg.package_dependencies_range }
    }
    if reference_or_alias.reference == "" {
        return PnpResult { status: PNP_ERROR_UNFULFILLED_PEER_DEPENDENCY, error_ident: ident, error_range: reference_or_alias.span }
    }
    if r.debug_logs != nil {
        let mutable reference_or_alias_str: string = ""
        if reference_or_alias.ident != "" {
            reference_or_alias_str = fmt::sprintf("[%q, %q]", reference_or_alias.ident, reference_or_alias.reference)
        } else {
            reference_or_alias_str = quote_or_null_if_empty(reference_or_alias.reference)
        }
        r.debug_logs.add_note(fmt::sprintf("  Found dependency locator: [%s, %s]", quote_or_null_if_empty(ident), reference_or_alias_str))
    }
    let mutable dependency_pkg: PnpPackage = PnpPackage {}
    if reference_or_alias.ident != "" {
        let alias_ = reference_or_alias
        (dependency_pkg, ok) = r.get_package(manifest, alias_.ident, alias_.reference)
        if not ok {
            return PnpResult { status: PNP_ERROR_GENERIC }
        }
    } else {
        (dependency_pkg, ok) = r.get_package(manifest, ident, reference_or_alias.reference)
        if not ok {
            return PnpResult { status: PNP_ERROR_GENERIC }
        }
    }
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("  Found package %q at %q", ident, dependency_pkg.package_location))
    }
    let pkg_dir_path = r.fs.join(manifest.abs_dir_path, dependency_pkg.package_location)
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("  Resolved %q via Yarn PnP to %q with subpath %q", specifier, pkg_dir_path, module_path))
    }
    return PnpResult { status: PNP_SUCCESS, pkg_dir_path: pkg_dir_path, pkg_ident: ident, pkg_subpath: module_path }
}

function (r: ResolverQuery).find_locator(manifest: &PnpData, module_url: string) -> (PnpIdentAndReference, boolean) {
    let (mutable relative_url, ok) = r.fs.rel(manifest.abs_dir_path, module_url)
    if not ok {
        return (PnpIdentAndReference {}, false)
    } else {
        relative_url = strings::replace_all(relative_url, "\\", "/")
    }
    if strings::has_prefix(relative_url, "./") {
        relative_url = relative_url[2..]
    }
    if (manifest.ignore_pattern_data != nil) and manifest.ignore_pattern_data.match_string(relative_url) {
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("  Ignoring %q because it matches \"ignorePatternData\"", relative_url))
        }
        return (PnpIdentAndReference {}, false)
    }
    if not strings::has_suffix(relative_url, "/") {
        relative_url += "/"
    }
    if not strings::has_prefix(relative_url, "./") and not strings::has_prefix(relative_url, "../") {
        relative_url = "./" + relative_url
    }
    loop {
        let (entry, ok_1) = manifest.package_locators_by_locations[relative_url]
        if not ok_1 or entry.discard_from_lookup {
            relative_url = relative_url[..<strings::last_index_byte(relative_url[..<relative_url.length() - 1], '/') + 1]
            if relative_url == "" {
                break
            }
            continue
        }
        return (entry.locator, true)
    }
    return (PnpIdentAndReference {}, false)
}

function (r: ResolverQuery).resolve_via_fallback(manifest: &PnpData, ident: string) -> (PnpIdentAndReference, boolean) {
    let (top_level_pkg, mutable ok) = r.get_package(manifest, "", "")
    if not ok {
        return (PnpIdentAndReference {}, false)
    }
    let (mutable reference_or_alias, _tmp) = top_level_pkg.package_dependencies[ident]
    ok = _tmp
    if ok {
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("    Found fallback for %q in \"packageDependencies\" of top-level package: [%s, %s]", ident, quote_or_null_if_empty(reference_or_alias.ident), quote_or_null_if_empty(reference_or_alias.reference)))
        }
        return (reference_or_alias, true)
    }
    (reference_or_alias, ok) = manifest.fallback_pool[ident]
    if r.debug_logs != nil {
        if ok {
            r.debug_logs.add_note(fmt::sprintf("    Found fallback for %q in \"fallbackPool\": [%s, %s]", ident, quote_or_null_if_empty(reference_or_alias.ident), quote_or_null_if_empty(reference_or_alias.reference)))
        } else {
            r.debug_logs.add_note(fmt::sprintf("    Failed to find fallback for %q in \"fallbackPool\"", ident))
        }
    }
    return (reference_or_alias, ok)
}

function (r: ResolverQuery).get_package(manifest: &PnpData, ident: string, reference: string) -> (PnpPackage, boolean) {
    {
        let (inner, ok) = manifest.package_registry_data[ident]
        if ok {
            {
                let (pkg, ok_1) = inner[reference]
                if ok_1 {
                    return (pkg, true)
                }
            }
        }
    }
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("  Yarn PnP invariant violation: GET_PACKAGE failed to find a package: [%s, %s]", quote_or_null_if_empty(ident), quote_or_null_if_empty(reference)))
    }
    return (PnpPackage {}, false)
}

function quote_or_null_if_empty(str: string) -> string {
    if str != "" {
        return fmt::sprintf("%q", str)
    }
    return "null"
}

function compile_yarn_pn_p_data(abs_path: string, abs_dir_path: string, json: js_ast::Expr, source: logger::Source) -> &PnpData {
    let mutable data = PnpData { abs_path: abs_path, abs_dir_path: abs_dir_path, tracker: logger::make_line_column_tracker(&source) }
    {
        let (value, _, ok) = get_property(json, "enableTopLevelFallback")
        if ok {
            {
                let (enable_top_level_fallback, ok_1) = get_bool(value)
                if ok_1 {
                    data.enable_top_level_fallback = enable_top_level_fallback
                }
            }
        }
    }
    {
        let (value_1, _, ok_2) = get_property(json, "fallbackExclusionList")
        if ok_2 {
            {
                let (array, ok_3) = try_as<&js_ast::EArray>(value_1.data)
                if ok_3 {
                    data.fallback_exclusion_list = ({string: {string: boolean}})::with_capacity(array.items.length())
                    for item in array.items {
                        {
                            let (tuple, ok_4) = try_as<&js_ast::EArray>(item.data)
                            if ok_4 and (tuple.items.length() == 2) {
                                {
                                    let (ident, ok_5) = get_string_or_null(tuple.items[0])
                                    if ok_5 {
                                        {
                                            let (array2, ok_6) = try_as<&js_ast::EArray>(tuple.items[1].data)
                                            if ok_6 {
                                                let mutable references = ({string: boolean})::with_capacity(array2.items.length())
                                                for item2 in array2.items {
                                                    {
                                                        let (reference, ok_7) = get_string(item2)
                                                        if ok_7 {
                                                            references[reference] = true
                                                        }
                                                    }
                                                }
                                                data.fallback_exclusion_list[ident] = references
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    {
        let (value_2, _, ok_8) = get_property(json, "fallbackPool")
        if ok_8 {
            {
                let (array_1, ok_9) = try_as<&js_ast::EArray>(value_2.data)
                if ok_9 {
                    data.fallback_pool = ({string: PnpIdentAndReference})::with_capacity(array_1.items.length())
                    for item_1 in array_1.items {
                        {
                            let (array2_1, ok_10) = try_as<&js_ast::EArray>(item_1.data)
                            if ok_10 and (array2_1.items.length() == 2) {
                                {
                                    let (ident_1, ok_11) = get_string(array2_1.items[0])
                                    if ok_11 {
                                        {
                                            let (dependency_target, ok_12) = get_dependency_target(array2_1.items[1])
                                            if ok_12 {
                                                data.fallback_pool[ident_1] = dependency_target
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    {
        let (value_3, _, ok_13) = get_property(json, "ignorePatternData")
        if ok_13 {
            {
                let (mutable ignore_pattern_data, ok_14) = get_string(value_3)
                if ok_14 {
                    ignore_pattern_data = strings::replace_all(ignore_pattern_data, "(?!\\.)", "")
                    ignore_pattern_data = strings::replace_all(ignore_pattern_data, "(?!(?:^|\\/)\\.)", "")
                    ignore_pattern_data = strings::replace_all(ignore_pattern_data, "(?!\\.{1,2}(?:\\/|$))", "")
                    ignore_pattern_data = strings::replace_all(ignore_pattern_data, "(?!(?:^|\\/)\\.{1,2}(?:\\/|$))", "")
                    {
                        let (reg, err) = regexp::compile(ignore_pattern_data)
                        if err == nil {
                            data.ignore_pattern_data = reg
                        } else {
                            data.invalid_ignore_pattern_data = ignore_pattern_data
                        }
                    }
                }
            }
        }
    }
    {
        let (value_4, _, ok_15) = get_property(json, "packageRegistryData")
        if ok_15 {
            {
                let (array_2, ok_16) = try_as<&js_ast::EArray>(value_4.data)
                if ok_16 {
                    data.package_registry_data = ({string: {string: PnpPackage}})::with_capacity(array_2.items.length())
                    data.package_locators_by_locations = ({string: PnpPackageLocatorByLocation})::new()
                    for item_2 in array_2.items {
                        {
                            let (tuple_1, ok_17) = try_as<&js_ast::EArray>(item_2.data)
                            if ok_17 and (tuple_1.items.length() == 2) {
                                {
                                    let (package_ident, ok_18) = get_string_or_null(tuple_1.items[0])
                                    if ok_18 {
                                        {
                                            let (array2_2, ok_19) = try_as<&js_ast::EArray>(tuple_1.items[1].data)
                                            if ok_19 {
                                                let mutable references_1 = ({string: PnpPackage})::with_capacity(array2_2.items.length())
                                                data.package_registry_data[package_ident] = references_1
                                                for item2_1 in array2_2.items {
                                                    {
                                                        let (tuple2, ok_20) = try_as<&js_ast::EArray>(item2_1.data)
                                                        if ok_20 and (tuple2.items.length() == 2) {
                                                            {
                                                                let (package_reference, ok_21) = get_string_or_null(tuple2.items[0])
                                                                if ok_21 {
                                                                    let pkg = tuple2.items[1]
                                                                    {
                                                                        let (package_location, _, ok_22) = get_property(pkg, "packageLocation")
                                                                        if ok_22 {
                                                                            {
                                                                                let (package_dependencies, _, ok_23) = get_property(pkg, "packageDependencies")
                                                                                if ok_23 {
                                                                                    {
                                                                                        let (package_location_1, ok_24) = get_string(package_location)
                                                                                        if ok_24 {
                                                                                            {
                                                                                                let (array3, ok_25) = try_as<&js_ast::EArray>(package_dependencies.data)
                                                                                                if ok_25 {
                                                                                                    let mutable deps = ({string: PnpIdentAndReference})::with_capacity(array3.items.length())
                                                                                                    let mutable discard_from_lookup = false
                                                                                                    for dep in array3.items {
                                                                                                        {
                                                                                                            let (array4, ok_26) = try_as<&js_ast::EArray>(dep.data)
                                                                                                            if ok_26 and (array4.items.length() == 2) {
                                                                                                                {
                                                                                                                    let (ident_2, ok_27) = get_string(array4.items[0])
                                                                                                                    if ok_27 {
                                                                                                                        {
                                                                                                                            let (dependency_target_1, ok_28) = get_dependency_target(array4.items[1])
                                                                                                                            if ok_28 {
                                                                                                                                deps[ident_2] = dependency_target_1
                                                                                                                            }
                                                                                                                        }
                                                                                                                    }
                                                                                                                }
                                                                                                            }
                                                                                                        }
                                                                                                    }
                                                                                                    {
                                                                                                        let (value_5, _, ok_29) = get_property(pkg, "discardFromLookup")
                                                                                                        if ok_29 {
                                                                                                            {
                                                                                                                let (value_6, ok_30) = get_bool(value_5)
                                                                                                                if ok_30 {
                                                                                                                    discard_from_lookup = value_6
                                                                                                                }
                                                                                                            }
                                                                                                        }
                                                                                                    }
                                                                                                    references_1[package_reference] = PnpPackage { package_location: package_location_1, package_dependencies: deps, package_dependencies_range: logger::Range { loc: package_dependencies.loc, len: (array3.close_bracket_loc.start + 1) - package_dependencies.loc.start }, discard_from_lookup: discard_from_lookup }
                                                                                                    {
                                                                                                        let (mutable entry, ok_31) = data.package_locators_by_locations[package_location_1]
                                                                                                        if not ok_31 {
                                                                                                            data.package_locators_by_locations[package_location_1] = PnpPackageLocatorByLocation { locator: PnpIdentAndReference { ident: package_ident, reference: package_reference }, discard_from_lookup: discard_from_lookup }
                                                                                                        } else {
                                                                                                            entry.discard_from_lookup = entry.discard_from_lookup and discard_from_lookup
                                                                                                            if not discard_from_lookup {
                                                                                                                entry.locator = PnpIdentAndReference { ident: package_ident, reference: package_reference }
                                                                                                            }
                                                                                                            data.package_locators_by_locations[package_location_1] = entry
                                                                                                        }
                                                                                                    }
                                                                                                }
                                                                                            }
                                                                                        }
                                                                                    }
                                                                                }
                                                                            }
                                                                        }
                                                                    }
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return &data
}

function get_string_or_null(json: js_ast::Expr) -> (string, boolean) {
    when json.data is {
        &js_ast::EString as value => {
            return (helpers::utf16_to_string(value.value), true)
        }
        &js_ast::ENull => {
            return ("", true)
        }
    }
    return ("", false)
}

function get_dependency_target(json: js_ast::Expr) -> (PnpIdentAndReference, boolean) {
    when json.data is {
        &js_ast::ENull => {
            return (PnpIdentAndReference { span: logger::Range { loc: json.loc, len: 4 } }, true)
        }
        &js_ast::EString as d => {
            return (PnpIdentAndReference { reference: helpers::utf16_to_string(d.value), span: logger::Range { loc: json.loc } }, true)
        }
        &js_ast::EArray as d => {
            if d.items.length() == 2 {
                {
                    let (name, ok) = get_string(d.items[0])
                    if ok {
                        {
                            let (reference, ok_1) = get_string(d.items[1])
                            if ok_1 {
                                return (PnpIdentAndReference { ident: name, reference: reference, span: logger::Range { loc: json.loc, len: (d.close_bracket_loc.start + 1) - json.loc.start } }, true)
                            }
                        }
                    }
                }
            }
        }
    }
    return (PnpIdentAndReference {}, false)
}

type PnpDataMode = uint8

const PNP_IGNORE_ERRORS_ABOUT_MISSING_FILES: PnpDataMode = 0
const PNP_REPORT_ERRORS_ABOUT_MISSING_FILES: PnpDataMode = 1

function (r: ResolverQuery).extract_yarn_pn_p_data_from_json(pnp_data_path: string, mode: PnpDataMode) -> (js_ast::Expr, logger::Source) {
    let mutable result: js_ast::Expr = js_ast::Expr {}
    _ = result
    let mutable source: logger::Source = logger::Source {}
    _ = source
    let (contents, err, original_error) = r.caches.fs_cache.read_file(r.fs, pnp_data_path)
    if (r.debug_logs != nil) and (original_error != nil) {
        r.debug_logs.add_note(fmt::sprintf("Failed to read file %q: %s", pnp_data_path, original_error.error()))
    }
    if err != nil {
        if (mode == PNP_REPORT_ERRORS_ABOUT_MISSING_FILES) or (err != syscall::ENOENT) {
            r.log.add_error(nil, logger::Range {}, fmt::sprintf("Cannot read file %q: %s", pretty_path(r.fs, logger::Path { text: pnp_data_path, namespace: "file" }), err.error()))
        }
        return (result, source)
    }
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("The file %q exists", pnp_data_path))
    }
    let key_path = logger::Path { text: pnp_data_path, namespace: "file" }
    source = logger::Source { key_path: key_path, pretty_path: pretty_path(r.fs, key_path), contents: contents }
    (result, _) = r.caches.json_cache.parse(r.log, source, js_parser::JSONOptions {})
    return (result, source)
}

function (r: ResolverQuery).try_to_extract_yarn_pn_p_data_from_js(pnp_data_path: string, mode: PnpDataMode) -> (js_ast::Expr, logger::Source) {
    let mutable source: logger::Source = logger::Source {}
    _ = source
    let (contents, err, original_error) = r.caches.fs_cache.read_file(r.fs, pnp_data_path)
    if (r.debug_logs != nil) and (original_error != nil) {
        r.debug_logs.add_note(fmt::sprintf("Failed to read file %q: %s", pnp_data_path, original_error.error()))
    }
    if err != nil {
        if (mode == PNP_REPORT_ERRORS_ABOUT_MISSING_FILES) or (err != syscall::ENOENT) {
            r.log.add_error(nil, logger::Range {}, fmt::sprintf("Cannot read file %q: %s", pretty_path(r.fs, logger::Path { text: pnp_data_path, namespace: "file" }), err.error()))
        }
        return (js_ast::Expr {}, source)
    }
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("The file %q exists", pnp_data_path))
    }
    let key_path = logger::Path { text: pnp_data_path, namespace: "file" }
    source = logger::Source { key_path: key_path, pretty_path: pretty_path(r.fs, key_path), contents: contents }
    let (ast, _) = r.caches.js_cache.parse(r.log, source, js_parser::options_for_yarn_pn_p())
    if (r.debug_logs != nil) and (ast.manifest_for_yarn_pn_p.data != nil) {
        r.debug_logs.add_note(fmt::sprintf("  Extracted JSON data from %q", pnp_data_path))
    }
    return (ast.manifest_for_yarn_pn_p, source)
}

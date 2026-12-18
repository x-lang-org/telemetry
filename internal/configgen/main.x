// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:generate go run . -w

// Package configgen generates the upload config file stored in the config.json
// file of golang.org/x/telemetry/config based on the chartconfig stored in
// config.txt.

module main

import bytes
import encoding.json
import flag
import fmt
import x.version
import log
import os
import os.exec
import path.filepath
import regexp
import slices
import sort
import strings
import "golang.org/x/mod/semver"
import "golang.org/x/telemetry/internal/chartconfig"
import "golang.org/x/telemetry/internal/telemetry"

let write = flag::bool_val("w", false, "if set, write the config file; otherwise, print to stdout")
let force = flag::bool_val("f", false, "if set, force the write of the config file even if the current content is still valid")
// SamplingRate is the fraction of otherwise uploadable reports that will be uploaded
export let sampling_rate = 1.0

// minimumPaddings maps from program name to padding used to determine whether
// an update of config.json is neccessary.
// The purpose of these paddings is to pad enough versions to do two patches
// releases tomorrow.
let minimum_paddings = ({string: Padding}) { "golang.org/x/tools/gopls": Padding { releases: 2, maj: 1, majmin: 1, patch: 2, pre: 2 }, "github.com/golang/vscode-go/vscgo": Padding { releases: 2, maj: 1, majmin: 1, patch: 2, pre: 0 }, "golang.org/x/vuln/cmd/govulncheck": Padding { releases: 2, maj: 1, majmin: 2, patch: 0, pre: 0 }, "github.com/go-delve/delve/cmd/dlv": Padding { releases: 1, maj: 0, majmin: 1, patch: 1, pre: 0 }, "golang.org/x/tools/cmd/goimports": Padding { releases: 2, maj: 0, majmin: 1, patch: 2, pre: 0 }, "golang.org/x/pkgsite/cmd/internal/pkgsite-cli": Padding { releases: 2, maj: 0, majmin: 1, patch: 2, pre: 0 } }

// regularPaddings maps from program name to padding used to reserve enough
// versions for a quarter.
let regular_paddings = ({string: Padding}) { "golang.org/x/tools/gopls": Padding { releases: 6, maj: 1, majmin: 3, patch: 6, pre: 4 }, "github.com/golang/vscode-go/vscgo": Padding { releases: 8, maj: 1, majmin: 4, patch: 5, pre: 0 }, "golang.org/x/vuln/cmd/govulncheck": Padding { releases: 4, maj: 1, majmin: 1, patch: 4, pre: 0 }, "github.com/go-delve/delve/cmd/dlv": Padding { releases: 2, maj: 0, majmin: 1, patch: 2, pre: 0 }, "golang.org/x/tools/cmd/goimports": Padding { releases: 6, maj: 1, majmin: 6, patch: 3, pre: 4 }, "golang.org/x/pkgsite/cmd/internal/pkgsite-cli": Padding { releases: 4, maj: 0, majmin: 2, patch: 4, pre: 0 } }

function main() {
    flag::parse()
    let (gcfgs, mutable err) = chartconfig::load()
    if err != nil {
        log::fatal(err)
    }
    let (u_cfg, _tmp) = generate(gcfgs, regular_paddings)
    err = _tmp
    if err != nil {
        log::fatal(err)
    }
    let (cfg_json, _tmp_1) = json::marshal_indent(u_cfg, "", "\t")
    err = _tmp_1
    if err != nil {
        log::fatal(err)
    }
    if not *write {
        fmt::println((cfg_json as string))
        os::exit(0)
    }
    let (config_file_1, _tmp_2) = config_file()
    err = _tmp_2
    if err != nil {
        log::fatalf("finding config file: %v", err)
    }
    if not *force {
        let (current_cfg, mutable err_1) = read_config(config_file_1)
        if err_1 != nil {
            log::fatal(err_1)
        }
        let (min_cfg, _tmp_3) = generate(gcfgs, minimum_paddings)
        err_1 = _tmp_3
        if err_1 != nil {
            log::fatal(err_1)
        }
        if contains(current_cfg, min_cfg) {
            fmt::fprintln(os::stderr, "not writing the config file as it is still valid; use -f to force")
            os::exit(0)
        }
    }
    {
        let mutable err_2 = os::write_file(config_file_1, cfg_json, 0666)
        if err_2 != nil {
            log::fatal(err_2)
        }
    }
}

// configFile returns the path to the x/telemetry/config config.json file in
// this repo.
//
// The file must already exist: this won't be a valid location if running from
// the module cache; this functionality only works when executed from the
// telemetry repo.
function config_file() -> (string, Error) {
    let (out, err) = exec::command("go", "list", "-f", "{{.Dir}}", "golang.org/x/telemetry/internal/configgen").output()
    if err != nil {
        return ("", err)
    }
    let dir = strings::trim_space((out as string))
    let config_file_1 = filepath::join(dir, "..", "..", "config", "config.json")
    {
        let (_, err_1) = os::stat(config_file_1)
        if err_1 != nil {
            return ("", err_1)
        }
    }
    return (config_file_1, nil)
}

function read_config(file: string) -> (&telemetry::UploadConfig, Error) {
    let (data, err) = os::read_file(file)
    if err != nil {
        return (nil, fmt::errorf("reading config file: %v", err))
    }
    let cfg = &telemetry::UploadConfig {}
    {
        let err_1 = json::unmarshal(data, cfg)
        if err_1 != nil {
            return (nil, fmt::errorf("unmarshalling config file: %v", err_1))
        }
    }
    return (cfg, nil)
}

// generate computes the upload config from chart configs and module
// information, returning the resulting formatted JSON.
function generate(gcfgs: [chartconfig::ChartConfig], paddings: {string: Padding}) -> (&telemetry::UploadConfig, Error) {
    let mutable ucfg = &telemetry::UploadConfig { goos: goos(), goarch: goarch(), sample_rate: sampling_rate }
    let mutable err: Error = nil
    (ucfg.go_version, err) = go_versions()
    if err != nil {
        return (nil, fmt::errorf("querying go info: %v", err))
    }
    for (i, r) in gcfgs {
        {
            let mutable err_1 = validate_chart_config(r)
            if err_1 != nil {
                return (nil, fmt::errorf("chart config #%d (%q): %v", i, r.title, err_1))
            }
        }
    }
    let mutable programs = ({string: &telemetry::ProgramConfig})::new()
    let mutable modules = ({string: string})::new()
    let mutable min_versions = ({string: string})::new()
    for gcfg in gcfgs {
        let mutable pcfg = programs[gcfg.program]
        if pcfg == nil {
            pcfg = &telemetry::ProgramConfig { name: gcfg.program }
            modules[gcfg.program] = gcfg.module
            programs[gcfg.program] = pcfg
            min_versions[gcfg.program] = gcfg.version
        }
        min_versions[gcfg.program] = min_version(min_versions[gcfg.program], gcfg.version)
        let ccfg = telemetry::CounterConfig { name: gcfg.counter, rate: 1.0, depth: gcfg.depth }
        if gcfg.depth > 0 {
            pcfg.stacks = pcfg.stacks.appending(ccfg)
        } else {
            pcfg.counters = pcfg.counters.appending(ccfg)
        }
    }
    for (_, p) in programs {
        let min_version_1 = min_versions[p.name]
        if telemetry::is_toolchain_program(p.name) {
            for v in ucfg.go_version {
                if not version::is_valid(v) {
                    continue
                }
                if (min_version_1 == "") or (version::compare(min_version_1, v) <= 0) {
                    p.versions = p.versions.appending(v)
                }
            }
        } else {
            let (mutable versions, mutable err_2) = list_proxy_versions(modules[p.name])
            if err_2 != nil {
                return (nil, fmt::errorf("listing versions for %q: %v", p.name, err_2))
            }
            let mutable i_1 = 0
            for v_1 in versions {
                if not semver::is_valid(v_1) {
                    return (nil, fmt::errorf("invalid semver %q returned from proxy for %q", v_1, p.name))
                }
                if (min_version_1 == "") or (semver::compare(min_version_1, v_1) <= 0) {
                    versions[i_1] = v_1
                    i_1 += 1
                }
            }
            {
                let (_, ok) = paddings[p.name]
                if not ok {
                    return (nil, fmt::errorf("padding not defined for program %q", p.name))
                }
            }
            p.versions = pad_versions(versions[..<i_1], prereleases_for_program(p.name), paddings[p.name])
        }
        ucfg.programs = ucfg.programs.appending(p)
    }
    sort::slice(ucfg.programs, function(i_2: integer, j: integer) -> boolean {
        return ucfg.programs[i_2].name < ucfg.programs[j].name
    })
    return (ucfg, nil)
}

// contains reports whether outer contains all program versions of inner, and
// is otherwise equivalent to inner.
function contains(outer: &telemetry::UploadConfig, inner: &telemetry::UploadConfig) -> boolean {
    if not slices::equal(outer.goarch, inner.goarch) {
        return false
    }
    if not slices::equal(outer.goos, inner.goos) {
        return false
    }
    if not slices::equal(outer.go_version, inner.go_version) {
        return false
    }
    for pi in inner.programs {
        let i = slices::index_func(outer.programs, function(po: &telemetry::ProgramConfig) -> boolean {
            return po.name == pi.name
        })
        if i < 0 {
            return false
        }
        let po_1 = outer.programs[i]
        if not slice_contains(po_1.versions, pi.versions) {
            return false
        }
        if not slices::equal(po_1.counters, pi.counters) {
            return false
        }
        if not slices::equal(po_1.stacks, pi.stacks) {
            return false
        }
    }
    for po_2 in outer.programs {
        if not slices::contains_func(inner.programs, function(pi_1: &telemetry::ProgramConfig) -> boolean {
            return pi_1.name == po_2.name
        }) {
            return false
        }
    }
    return true
}

function slice_contains<T: Comparable>(outer: [T], inner: [T]) -> boolean {
    let m = to_map(outer)
    for v in inner {
        if not m[v] {
            return false
        }
    }
    return true
}

function to_map<T: Comparable>(s: [T]) -> {T: boolean} {
    let mutable m = ({T: boolean})::new()
    for v in s {
        m[v] = true
    }
    return m
}

// prereleasesForProgram returns the set of prereleases to use for the provided
// program. We may need to customize this for the conventions of different
// programs.
function prereleases_for_program(program: string) -> [string] {
    return ([string]) { "pre.1", "pre.2", "pre.3", "pre.4", "pre.5", "pre.6", "pre.7", "pre.8" }
}

// minVersion returns the lesser semantic version of v1 and v2.
//
// As a special case, the empty string is treated as an absolute minimum
// (empty => all versions are greater).
function min_version(v1: string, v2: string) -> string {
    if (v1 == "") or (v2 == "") {
        return ""
    }
    if semver::compare(v1, v2) > 0 {
        return v2
    }
    return v1
}

// goos returns a sorted slice of known GOOS values.
function goos() -> [string] {
    let mutable gooses: [string] = nil
    for (goos_1, _) in known_os {
        gooses = gooses.appending(goos_1)
    }
    sort::strings(gooses)
    return gooses
}

// goarch returns a sorted slice of known GOARCH values.
function goarch() -> [string] {
    let mutable arches: [string] = nil
    for (arch, _) in known_arch {
        arches = arches.appending(arch)
    }
    sort::strings(arches)
    return arches
}

// goInfo queries the proxy for information about go distributions, including
// versions, GOOS, and GOARCH values.
function go_versions() -> ([string], Error) {
    let (proxy_versions, err) = list_proxy_versions("golang.org/toolchain")
    if err != nil {
        return (nil, fmt::errorf("listing toolchain versions: %v", err))
    }
    let go_version_rx = regexp::must_compile("^-(go.+)\\.[^.]+-[^.]+$")
    let mutable ver_set = ({string: struct {}})::new()
    for v in proxy_versions {
        let pre = semver::prerelease(v)
        let match = go_version_rx.find_string_submatch(pre)
        if match == nil {
            return (nil, fmt::errorf("proxy version %q does not match prerelease regexp %q", v, go_version_rx))
        }
        ver_set[match[1]] = struct {} {}
    }
    let mutable vers: [string] = nil
    for (v_1, _) in ver_set {
        vers = vers.appending(v_1)
    }
    sort::sort((vers as ByGoVersion))
    return (vers, nil)
}

type ByGoVersion = [string]

export function (vs: ByGoVersion).len() -> integer {
    return vs.length()
}

export function (mutable vs: ByGoVersion).swap(i: integer, j: integer) {
    (vs[i], vs[j]) = (vs[j], vs[i])
}

export function (vs: ByGoVersion).less(i: integer, j: integer) -> boolean {
    let cmp = version::compare(vs[i], vs[j])
    if cmp != 0 {
        return cmp < 0
    }
    return vs[i] < vs[j]
}

// versionsForTesting contains versions to use for testing, rather than
// querying the proxy.
let mutable versions_for_testing: {string: [string]}

// listProxyVersions queries the Go module mirror for published versions of the
// given modulePath.
//
// modulePath must be lower-case (or already escaped): this function doesn't do
// any escaping of upper-cased letters, as is required by the proxy prototol
// (https://go.dev/ref/mod#goproxy-protocol).
function list_proxy_versions(module_path: string) -> ([string], Error) {
    let (list_dir, mutable err) = os::mkdir_temp("", "")
    if err != nil {
        return (nil, err)
    }
    defer os::remove_all(list_dir)
    {
        let (vers, ok) = versions_for_testing[module_path]
        if ok {
            return (vers, nil)
        }
    }
    let mutable cmd = exec::command("go", "list", "-m", "--versions", module_path)
    cmd.dir = list_dir
    let stderr: bytes::Buffer = bytes::Buffer {}
    cmd.stderr = &stderr
    let (out, _tmp) = cmd.output()
    err = _tmp
    if err != nil {
        return (nil, fmt::errorf("listing versions: %v (stderr: %v)", err, stderr.string()))
    }
    let fields = strings::fields(strings::trim_space((out as string)))
    if fields.length() == 0 {
        return (nil, fmt::errorf("invalid version list output: %q", (out as string)))
    }
    return (fields[1..], nil)
}

// padding defines constraints on additional versions to pad.
//
// These constraints help restrict version padding to "reasonable" versions,
// based on heuristics such as "we never do more than 3 prereleases for a given
// version" or "we never have more than 5 patch versions" or "we can't do more
// than 10 total releases over that time period". See the field documentation
// for details.
struct Padding {
    releases: integer,
    maj: integer,
    majmin: integer,
    patch: integer,
    pre: integer,
}

// padVersions pads the existing version list with potential next versions, so
// that we don't have to wait an additional day to start getting reports for a
// newly tagged version.
//
// The prereleases argument may be supplied to provide a set of potential
// prerelease candidates. For example, if the program releases prereleases of
// the form "-pre.N", prereleases should be {"pre.1", "pre.2", ...}. For each
// potential next release version, the next two prerelease versions will be
// selected out of the provided set of prereleases.
function pad_versions(mutable versions: [string], prerelease_patterns: [string], padding: Padding) -> [string] {
    versions = slices::clone(versions)
    semver::sort(versions)
    let mutable latest_release = "v0.0.0"
    let mutable all = ({string: boolean})::new()
    for v in versions {
        let cv = semver::canonical(v)
        all[cv] = true
        if (semver::prerelease(cv) == "") and (semver::compare(latest_release, cv) < 0) {
            latest_release = cv
        }
    }
    let (parsed_latest, ok) = parse_semver(latest_release)
    if not ok {
        panic(fmt::sprintf("unable to parse latest release version %q", latest_release))
    }
    let versions_to_pad = ([Semversion]) { parsed_latest }
    let mutable maj: integer = 0
    let mutable min_1: integer = 0
    let mutable patch: integer = 0
    for to_pad in versions_to_pad {
        {
            let mutable maj_padding = 0
            while maj_padding <= padding.maj {
                maj = to_pad.major + maj_padding
                {
                    let mutable min_padding = 0
                    while (min_padding + maj_padding) <= padding.majmin {
                        if maj_padding == 0 {
                            min_1 = to_pad.minor + min_padding
                        } else {
                            min_1 = min_padding
                        }
                        {
                            let mutable patch_padding = 0
                            while patch_padding <= padding.patch {
                                let releases = maj_padding + min_padding + patch_padding
                                if (releases == 0) or (releases > padding.releases) {
                                    patch_padding += 1
                                    continue
                                }
                                if (maj_padding == 0) and (min_padding == 0) {
                                    patch = to_pad.patch + patch_padding
                                } else {
                                    patch = patch_padding
                                }
                                let v_1 = fmt::sprintf("v%d.%d.%d", maj, min_1, patch)
                                if all[v_1] {
                                    patch_padding += 1
                                    continue
                                }
                                versions = versions.appending(v_1)
                                let mutable next_prerelease = 0
                                for (i, patt) in prerelease_patterns {
                                    let pre = fmt::sprintf("%s-%s", v_1, patt)
                                    if all[pre] {
                                        next_prerelease = i + 1
                                    }
                                }
                                {
                                    let mutable i_1 = next_prerelease
                                    while (i_1 < prerelease_patterns.length()) and (i_1 < padding.pre) {
                                        let pre_1 = fmt::sprintf("%s-%s", v_1, prerelease_patterns[i_1])
                                        versions = versions.appending(pre_1)
                                        i_1 += 1
                                    }
                                }
                                patch_padding += 1
                            }
                        }
                        min_padding += 1
                    }
                }
                maj_padding += 1
            }
        }
    }
    semver::sort(versions)
    return versions
}

// version is a parsed semantic version.
struct Semversion {
    major: integer,
    minor: integer,
    patch: integer,
    pre: string,
}

// parseSemver attempts to parse semver components out of the provided semver
// v. If v is not valid semver in canonical form, parseSemver returns _, _, _,
// _, false.
function parse_semver(mutable v: string) -> (Semversion, boolean) {
    let mutable ok: boolean = false
    _ = ok
    let mutable parsed: Semversion = Semversion {}
    (v, parsed.pre, _) = strings::cut(v, "-")
    {
        let (_, err) = fmt::sscanf(v, "v%d.%d.%d", &parsed.major, &parsed.minor, &parsed.patch)
        if err == nil {
            ok = true
        }
    }
    return (parsed, ok)
}

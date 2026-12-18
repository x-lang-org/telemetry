// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// package config provides methods for loading and querying a
// telemetry upload config file.

module config

import encoding.json
import os
import strings
import "golang.org/x/telemetry/internal/telemetry"

// Config is a wrapper around telemetry.UploadConfig that provides some
// convenience methods for checking the contents of a report.
export struct Config {
    export &telemetry::UploadConfig,
    program: {string: boolean},
    goos: {string: boolean},
    goarch: {string: boolean},
    goversion: {string: boolean},
    pgversion: {Pgkey: boolean},
    pgcounter: {Pgkey: boolean},
    pgcounterprefix: {Pgkey: boolean},
    pgstack: {Pgkey: boolean},
    rate_field: {Pgkey: float},
}

struct Pgkey {
    program: string,
    key: string,
}

export function read_config(file: string) -> (&Config, Error) {
    let (data, err) = os::read_file(file)
    if err != nil {
        return (nil, err)
    }
    let cfg: telemetry::UploadConfig = telemetry::UploadConfig {}
    {
        let err_1 = json::unmarshal(data, &cfg)
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    return (new_config(&cfg), nil)
}

export function new_config(cfg: &telemetry::UploadConfig) -> &Config {
    let mutable ucfg = Config { UploadConfig: cfg }
    ucfg.goos = set(ucfg.UploadConfig.goos)
    ucfg.goarch = set(ucfg.UploadConfig.goarch)
    ucfg.goversion = set(ucfg.go_version)
    ucfg.program = ({string: boolean})::with_capacity(ucfg.programs.length())
    ucfg.pgversion = ({Pgkey: boolean})::with_capacity(ucfg.programs.length())
    ucfg.pgcounter = ({Pgkey: boolean})::with_capacity(ucfg.programs.length())
    ucfg.pgcounterprefix = ({Pgkey: boolean})::with_capacity(ucfg.programs.length())
    ucfg.pgstack = ({Pgkey: boolean})::with_capacity(ucfg.programs.length())
    ucfg.rate_field = ({Pgkey: float})::new()
    for p in ucfg.programs {
        ucfg.program[p.name] = true
        for v in p.versions {
            ucfg.pgversion[Pgkey { program: p.name, key: v }] = true
        }
        for c in p.counters {
            for e in expand(c.name) {
                ucfg.pgcounter[Pgkey { program: p.name, key: e }] = true
                ucfg.rate_field[Pgkey { program: p.name, key: e }] = c.rate
            }
            let (prefix, _, found) = strings::cut(c.name, ":")
            if found {
                ucfg.pgcounterprefix[Pgkey { program: p.name, key: prefix }] = true
            }
        }
        for s in p.stacks {
            ucfg.pgstack[Pgkey { program: p.name, key: s.name }] = true
            ucfg.rate_field[Pgkey { program: p.name, key: s.name }] = s.rate
        }
    }
    return &ucfg
}

export function (r: &Config).has_program(s: string) -> boolean {
    return r.program[s]
}

export function (r: &Config).has_goos(s: string) -> boolean {
    return r.goos[s]
}

export function (r: &Config).has_goarch(s: string) -> boolean {
    return r.goarch[s]
}

export function (r: &Config).has_go_version(s: string) -> boolean {
    return r.goversion[s]
}

export function (r: &Config).has_version(program: string, version: string) -> boolean {
    return r.pgversion[Pgkey { program: program, key: version }]
}

export function (r: &Config).has_counter(program: string, counter: string) -> boolean {
    return r.pgcounter[Pgkey { program: program, key: counter }]
}

export function (r: &Config).has_counter_prefix(program: string, prefix: string) -> boolean {
    return r.pgcounterprefix[Pgkey { program: program, key: prefix }]
}

export function (r: &Config).has_stack(program: string, stack: string) -> boolean {
    return r.pgstack[Pgkey { program: program, key: stack }]
}

export function (r: &Config).rate(program: string, name: string) -> float {
    return r.rate_field[Pgkey { program: program, key: name }]
}

function set(slice: [string]) -> {string: boolean} {
    let mutable s = ({string: boolean})::with_capacity(slice.length())
    for v in slice {
        s[v] = true
    }
    return s
}

// Expand takes a counter defined with buckets and expands it into distinct
// strings for each bucket.
export function expand(counter: string) -> [string] {
    let (prefix, rest, has_buckets) = strings::cut(counter, "{")
    let mutable counters: [string] = nil
    if has_buckets {
        let buckets = strings::split(strings::trim_suffix(rest, "}"), ",")
        for b in buckets {
            counters = counters.appending(prefix + b)
        }
    } else {
        counters = counters.appending(prefix)
    }
    return counters
}

// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// countertest provides testing utilities for counters.
// This package cannot be used except for testing.

module countertest

import sync
import testing
import "golang.org/x/telemetry/counter"
import "golang.org/x/telemetry/internal/counter" as ic
import "golang.org/x/telemetry/internal/telemetry"

let mutable opened_mu: sync::Mutex
let mutable opened: boolean

// SupportedPlatform reports if this platform supports Open()
export const SUPPORTED_PLATFORM = not telemetry::DISABLED_ON_PLATFORM

function is_open() -> boolean {
    opened_mu.lock()
    defer opened_mu.unlock()
    return opened
}

// Open enables telemetry data writing to disk.
// This is supposed to be called once during the program execution
// (i.e. typically in TestMain), and must not be used with
// golang.org/x/telemetry/counter.Open.
export function open(telemetry_dir: string) {
    opened_mu.lock()
    defer opened_mu.unlock()
    if opened {
        panic("Open was called more than once")
    }
    telemetry::default = telemetry::new_dir(telemetry_dir)
    counter::open()
    opened = true
}

// ReadCounter reads the given counter.
export function read_counter(c: &counter::Counter) -> (uint64, Error) {
    return ic::read(c)
}

// ReadStackCounter reads the given StackCounter.
export function read_stack_counter(c: &counter::StackCounter) -> ({string: uint64}, Error) {
    return ic::read_stack(c)
}

// ReadFile reads the counters and stack counters from the given file.
export function read_file(name: string) -> ({string: uint64}, {string: uint64}, Error) {
    return ic::read_file(name)
}

function init() {
    if not testing::testing() {
        panic("use of this package is disallowed in non-testing code")
    }
}

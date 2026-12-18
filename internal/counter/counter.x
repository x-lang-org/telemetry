// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package internal/counter implements the internals of the public counter package.
// In addition to the public API, this package also includes APIs to parse and
// manage the counter files, needed by the upload package.

module counter

import fmt
import os
import runtime
import strings
import sync.atomic

// Note: not using internal/godebug, so that internal/godebug can use
// internal/counter.
let debug_counter = strings::contains(os::getenv("GODEBUG"), "countertrace=1")
export let mutable crash_on_bugs = false

// debugPrintf formats a debug message if GODEBUG=countertrace=1.
function debug_printf(mutable format: string, args: [any]...) {
    if debug_counter {
        if (format.length() == 0) or (format[format.length() - 1] != '\n') {
            format += "\n"
        }
        fmt::fprintf(os::stderr, "counter: " + format, args...)
    }
}

// debugFatalf logs a fatal error if GODEBUG=countertrace=1.
function debug_fatalf(mutable format: string, args: [any]...) {
    if debug_counter or crash_on_bugs {
        if (format.length() == 0) or (format[format.length() - 1] != '\n') {
            format += "\n"
        }
        fmt::fprintf(os::stderr, "counter bug: " + format, args...)
        os::exit(1)
    }
}

// A Counter is a single named event counter.
// A Counter is safe for use by multiple goroutines simultaneously.
//
// Counters should typically be created using New
// and stored as global variables, like:
//
//	package mypackage
//	var errorCount = counter.New("mypackage/errors")
//
// (The initialization of errorCount in this example is handled
// entirely by the compiler and linker; this line executes no code
// at program startup.)
//
// Then code can call Add to increment the counter
// each time the corresponding event is observed.
//
// Although it is possible to use New to create
// a Counter each time a particular event needs to be recorded,
// that usage fails to amortize the construction cost over
// multiple calls to Add, so it is more expensive and not recommended.
export struct Counter {
    name_field: string,
    file: &File_1,
    next: atomic::Pointer<Counter>,
    state: CounterState,
    ptr: CounterPtr,
}

export function (c: &Counter).name() -> string {
    return c.name_field
}

struct CounterPtr {
    m: &MappedFile,
    count: &atomic::Uint64,
}

struct CounterState {
    bits: atomic::Uint64,
}

function (s: &CounterState).load() -> CounterStateBits {
    return (s.bits.load() as CounterStateBits)
}

function (s: &CounterState).update(old: &CounterStateBits, new_1: CounterStateBits) -> boolean {
    if s.bits.compare_and_swap(((*old) as uint64), (new_1 as uint64)) {
        *old = new_1
        return true
    }
    return false
}

type CounterStateBits = uint64

const STATE_READERS: CounterStateBits = (1 << 30) - 1
const STATE_LOCKED: CounterStateBits = STATE_READERS
const STATE_HAVE_PTR: CounterStateBits = 1 << 30
const STATE_EXTRA_SHIFT = 31
const STATE_EXTRA: CounterStateBits = (1 << 64) - (1 << STATE_EXTRA_SHIFT)

function (b: CounterStateBits).readers() -> integer {
    return ((b & STATE_READERS) as integer)
}

function (b: CounterStateBits).locked() -> boolean {
    return (b & STATE_READERS) == STATE_LOCKED
}

function (b: CounterStateBits).have_ptr() -> boolean {
    return (b & STATE_HAVE_PTR) != 0
}

function (b: CounterStateBits).extra() -> uint64 {
    return ((b & STATE_EXTRA) as uint64) >> STATE_EXTRA_SHIFT
}

function (b: CounterStateBits).inc_reader() -> CounterStateBits {
    return b + 1
}

function (b: CounterStateBits).dec_reader() -> CounterStateBits {
    return b - 1
}

function (b: CounterStateBits).set_locked() -> CounterStateBits {
    return b | STATE_LOCKED
}

function (b: CounterStateBits).clear_locked() -> CounterStateBits {
    return b & ~(STATE_LOCKED as CounterStateBits)
}

function (b: CounterStateBits).set_have_ptr() -> CounterStateBits {
    return b | STATE_HAVE_PTR
}

function (b: CounterStateBits).clear_have_ptr() -> CounterStateBits {
    return b & ~(STATE_HAVE_PTR as CounterStateBits)
}

function (b: CounterStateBits).clear_extra() -> CounterStateBits {
    return b & ~(STATE_EXTRA as CounterStateBits)
}

function (b: CounterStateBits).add_extra(n: uint64) -> CounterStateBits {
    const MAX_EXTRA = (STATE_EXTRA as uint64) >> STATE_EXTRA_SHIFT
    let mutable x = b.extra()
    if ((x + n) < x) or ((x + n) > MAX_EXTRA) {
        x = MAX_EXTRA
    } else {
        x += n
    }
    return b.clear_extra() | ((x as CounterStateBits) << STATE_EXTRA_SHIFT)
}

// New returns a counter with the given name.
// New can be called in global initializers and will be compiled down to
// linker-initialized data. That is, calling New to initialize a global
// has no cost at program startup.
export function new(name: string) -> &Counter {
    return &Counter { name_field: name, file: &default_file }
}

// Inc adds 1 to the counter.
export function (c: &Counter).inc() {
    c.add(1)
}

// Add adds n to the counter. n cannot be negative, as counts cannot decrease.
export function (c: &Counter).add(n: int64) {
    debug_printf("Add %q += %d", c.name_field, n)
    if n < 0 {
        panic("Counter.Add negative")
    }
    if n == 0 {
        return
    }
    c.file.register(c)
    let mutable state = c.state.load()
    while true {
        when {
            (not state.locked() and state.have_ptr()) => {
                if not c.state.update(&state, state.inc_reader()) {
                    state = c.state.load()
                    continue
                }
                if c.ptr.count == nil {
                    while not c.state.update(&state, state.add_extra((n as uint64))) {
                        state = c.state.load()
                    }
                    debug_printf("Add %q += %d: nil extra=%d\n", c.name_field, n, state.extra())
                } else {
                    let sum = c.add_1((n as uint64))
                    debug_printf("Add %q += %d: count=%d\n", c.name_field, n, sum)
                }
                c.release_reader(state)
                return
            }
            state.locked() => {
                if not c.state.update(&state, state.add_extra((n as uint64))) {
                    state = c.state.load()
                    continue
                }
                debug_printf("Add %q += %d: locked extra=%d\n", c.name_field, n, state.extra())
                return
            }
            not state.have_ptr() => {
                if not c.state.update(&state, state.add_extra((n as uint64)).set_locked()) {
                    state = c.state.load()
                    continue
                }
                debug_printf("Add %q += %d: noptr extra=%d\n", c.name_field, n, state.extra())
                c.release_lock(state)
                return
            }
        }
        state = c.state.load()
    }
}

function (c: &Counter).release_reader(mutable state: CounterStateBits) {
    while true {
        if (state.readers() == 1) and not state.have_ptr() {
            if not c.state.update(&state, state.set_locked()) {
                state = c.state.load()
                continue
            }
            debug_printf("releaseReader %s: last reader, need ptr\n", c.name_field)
            c.release_lock(state)
            return
        }
        if not c.state.update(&state, state.dec_reader()) {
            state = c.state.load()
            continue
        }
        debug_printf("releaseReader %s: released (%d readers now)\n", c.name_field, state.readers())
        return
        state = c.state.load()
    }
}

function (mutable c: &Counter).release_lock(mutable state: CounterStateBits) {
    while true {
        if not state.have_ptr() {
            if not c.state.update(&state, state.set_have_ptr()) {
                state = c.state.load()
                continue
            }
            debug_printf("releaseLock %s: reset havePtr (extra=%d)\n", c.name_field, state.extra())
            c.ptr = CounterPtr { m: nil, count: nil }
            if state.extra() != 0 {
                c.ptr = c.file.lookup(c.name_field)
                debug_printf("releaseLock %s: ptr=%v\n", c.name_field, c.ptr)
            }
        }
        {
            let extra = state.extra()
            if (extra != 0) and (c.ptr.count != nil) {
                if not c.state.update(&state, state.clear_extra()) {
                    state = c.state.load()
                    continue
                }
                let sum = c.add_1(extra)
                debug_printf("releaseLock %s: flush extra=%d -> count=%d\n", c.name_field, extra, sum)
            }
        }
        if not c.state.update(&state, state.clear_locked()) {
            state = c.state.load()
            continue
        }
        debug_printf("releaseLock %s: unlocked\n", c.name_field)
        return
        state = c.state.load()
    }
}

// add wraps the atomic.Uint64.Add operation to handle integer overflow.
function (c: &Counter).add_1(n: uint64) -> uint64 {
    let count = c.ptr.count
    loop {
        let old = count.load()
        let mutable sum = old + n
        if sum < old {
            sum = ~(0 as uint64)
        }
        if count.compare_and_swap(old, sum) {
            runtime::keep_alive(c.ptr.m)
            return sum
        }
    }
}

function (c: &Counter).invalidate() {
    loop {
        let state = c.state.load()
        if not state.have_ptr() {
            debug_printf("invalidate %s: no ptr\n", c.name_field)
            return
        }
        if c.state.update(&state, state.clear_have_ptr()) {
            debug_printf("invalidate %s: cleared havePtr\n", c.name_field)
            return
        }
    }
}

function (c: &Counter).refresh() {
    loop {
        let state = c.state.load()
        if state.have_ptr() or (state.readers() > 0) or (state.extra() == 0) {
            debug_printf("refresh %s: havePtr=%v readers=%d extra=%d\n", c.name_field, state.have_ptr(), state.readers(), state.extra())
            return
        }
        if c.state.update(&state, state.set_locked()) {
            debug_printf("refresh %s: locked havePtr=%v readers=%d extra=%d\n", c.name_field, state.have_ptr(), state.readers(), state.extra())
            c.release_lock(state)
            return
        }
    }
}

// Read reads the given counter.
// This is the implementation of x/telemetry/counter/countertest.ReadCounter.
export function read(c: &Counter) -> (uint64, Error) {
    if c.file.current.load() == nil {
        return (c.state.load().extra(), nil)
    }
    let (pf, err) = read_file_1(c.file)
    if err != nil {
        return (0, err)
    }
    let (v, ok) = pf.count[decode_stack(c.name())]
    if not ok {
        return (v, fmt::errorf("not found:%q", decode_stack(c.name())))
    }
    return (v, nil)
}

function read_file_1(f: &File_1) -> (&File, Error) {
    if f == nil {
        debug_printf("No file")
        return (nil, fmt::errorf("counter is not initialized - was Open called?"))
    }
    f.rotate1()
    if f.err != nil {
        return (nil, fmt::errorf("failed to rotate mapped file - %v", f.err))
    }
    let current = f.current.load()
    if current == nil {
        return (nil, fmt::errorf("counter has no mapped file"))
    }
    let name = current.f.name()
    let (data, mutable err) = read_mapped(name)
    if err != nil {
        return (nil, fmt::errorf("failed to read from file: %v", err))
    }
    let (pf, _tmp) = parse(name, data)
    err = _tmp
    if err != nil {
        return (nil, fmt::errorf("failed to parse: %v", err))
    }
    return (pf, nil)
}

// ReadFile reads the counters and stack counters from the given file.
// This is the implementation of x/telemetry/counter/countertest.ReadFile.
export function read_file(name: string) -> ({string: uint64}, {string: uint64}, Error) {
    let mutable counters: {string: uint64} = nil
    _ = counters
    let mutable stack_counters: {string: uint64} = nil
    _ = stack_counters
    let (data, mutable err) = read_mapped(name)
    if err != nil {
        return (nil, nil, fmt::errorf("failed to read from file: %v", err))
    }
    let (pf, _tmp) = parse(name, data)
    err = _tmp
    if err != nil {
        return (nil, nil, fmt::errorf("failed to parse: %v", err))
    }
    counters = ({string: uint64})::new()
    stack_counters = ({string: uint64})::new()
    for (k, v) in pf.count {
        if is_stack_counter(k) {
            stack_counters[decode_stack(k)] = v
        } else {
            counters[k] = v
        }
    }
    return (counters, stack_counters, nil)
}

// ReadMapped reads the contents of the given file by memory mapping.
//
// This avoids file synchronization issues.
export function read_mapped(name: string) -> ([byte], Error) {
    let (f, mutable err) = os::open_file(name, os::O_RDWR, 0666)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    let (fi, _tmp) = f.stat()
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    let (mapping, _tmp_1) = memmap(f)
    err = _tmp_1
    if err != nil {
        return (nil, err)
    }
    let data = ([byte])::with_length(fi.size())
    data.copy_from(mapping.data)
    munmap(mapping)
    return (data, nil)
}

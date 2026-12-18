// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module crashmonitor

import bytes
import fmt
import io
import log
import os
import reflect
import runtime.debug
import strconv
import strings
import "golang.org/x/telemetry/internal/counter"

// Parent sets up the parent side of the crashmonitor. It requires
// exclusive use of a writable pipe connected to the child process's stdin.
export function parent(pipe: &os::File) {
    write_sentinel(pipe)
    debug::set_traceback("system")
    debug::set_crash_output(pipe, debug::CrashOptions {})
}

// Child runs the part of the crashmonitor that runs in the child process.
// It expects its stdin to be connected via a pipe to the parent which has
// run Parent.
export function child() {
    let (data, mutable err) = io::read_all(os::stdin)
    if err != nil {
        log::fatalf("failed to read from input pipe: %v", err)
    }
    if bytes::count(data, ("\n" as [byte])) < 2 {
        child_exit_hook()
        os::exit(0)
    }
    log::printf("parent reported crash:\n%s", data)
    let (name, _tmp) = telemetry_counter_name(data)
    err = _tmp
    if err != nil {
        increment_counter("crash/malformed")
        let (f, mutable err_1) = os::create_temp(os::temp_dir(), "*.crash")
        if err_1 != nil {
            log::fatal(err_1)
        }
        {
            let (_, mutable err_2) = f.write(data)
            if err_2 != nil {
                log::fatal(err_2)
            }
        }
        {
            let mutable err_3 = f.close()
            if err_3 != nil {
                log::fatal(err_3)
            }
        }
        log::printf("failed to report crash to telemetry: %v", err_1)
        log::fatalf("crash report saved at %s", f.name())
    }
    increment_counter(name)
    child_exit_hook()
    log::fatalf("telemetry crash recorded")
}

// (stubbed by test)
let mutable increment_counter = function(name_1: string) {
    counter::new(name_1).inc()
}
let mutable child_exit_hook = function() {
}

// The sentinel function returns its address. The difference between
// this value as observed by calls in two different processes of the
// same executable tells us the relative offset of their text segments.
//
// It would be nice if SetCrashOutput took care of this as it's fiddly
// and likely to confuse every user at first.
function sentinel() -> uint64 {
    return (reflect::value_of(sentinel).pointer() as uint64)
}

function write_sentinel(out: io::Writer) {
    fmt::fprintf(out, "sentinel %x\n", sentinel())
}

// telemetryCounterName parses a crash report produced by the Go
// runtime, extracts the stack of the first runnable goroutine,
// converts each line into telemetry form ("symbol:relative-line"),
// and returns this as the name of a counter.
function telemetry_counter_name(crash: [byte]) -> (string, Error) {
    let (mutable pcs, err) = parse_stack_p_cs((crash as string))
    if err != nil {
        return ("", err)
    }
    pcs = pcs[..<min(pcs.length(), 16)]
    if pcs.length() == 0 {
        return ("crash/no-running-goroutine", nil)
    }
    const PREFIX = "crash/crash"
    return (counter::encode_stack(pcs, PREFIX), nil)
}

// parseStackPCs parses the parent process's program counters for the
// first running goroutine out of a GOTRACEBACK=system traceback,
// adjusting them so that they are valid for the child process's text
// segment.
//
// This function returns only program counter values, ensuring that
// there is no possibility of strings from the crash report (which may
// contain PII) leaking into the telemetry system.
function parse_stack_p_cs(crash: string) -> ([uintptr], Error) {
    let get_symbol = function(line: string) -> (string, Error) {
        let mutable prev: character = 0
        for (i, c) in line {
            if line[i] != '(' {
                prev = c
                continue
            }
            if prev == '.' {
                prev = c
                continue
            }
            return (line[..<i], nil)
        }
        return ("", fmt::errorf("no symbol for stack frame: %s", line))
    }
    let get_pc = function(line_1: string) -> (uint64, Error) {
        let (_, pcstr, ok) = strings::cut(line_1, " pc=")
        if not ok {
            return (0, fmt::errorf("no pc= for stack frame: %s", line_1))
        }
        return strconv::parse_uint(pcstr, 0, 64)
    }
    struct Goroutine {
        id: uint64,
        pcs: [uintptr],
        system: boolean,
    }
    let mutable glist: [&Goroutine] = nil
    let parent_sentinel: uint64 = 0
    let child_sentinel = sentinel()
    let lines = strings::split(crash, "\n")
    // Parsing state for the current goroutine.
    let mutable g: &Goroutine = nil
    let mutable sym_line = true
    let mutable curr_symbol: string = ""
    let mutable prev_symbol: string = ""
    for line_2 in lines {
        if (parent_sentinel == 0) and strings::has_prefix(line_2, "sentinel ") {
            let (_, mutable err) = fmt::sscanf(line_2, "sentinel %x", &parent_sentinel)
            if err != nil {
                return (nil, fmt::errorf("can't read sentinel line"))
            }
            continue
        }
        if strings::has_prefix(line_2, "goroutine ") {
            if parent_sentinel == 0 {
                return (nil, fmt::errorf("no sentinel value in crash report"))
            }
            let is_g0 = strings::has_prefix(line_2, "goroutine 0 ")
            let is_running = strings::contains(line_2, " [running]:")
            if is_g0 or is_running {
                let mutable id: uint64 = 0
                {
                    let parts = strings::fields(line_2)
                    if parts.length() > 1 {
                        (id, _) = strconv::parse_uint(parts[1], 10, 64)
                    }
                }
                g = &Goroutine { id: id }
                glist = glist.appending(g)
                sym_line = true
                curr_symbol = ""
                prev_symbol = ""
            } else {
                g = nil
            }
            continue
        }
        if g == nil {
            continue
        }
        if (line_2 == "") or strings::has_prefix(line_2, "created by ") {
            g = nil
            continue
        }
        if sym_line {
            let mutable err_1: Error = nil
            (curr_symbol, err_1) = get_symbol(line_2)
            if err_1 != nil {
                return (nil, fmt::errorf("error extracting symbol: %v", err_1))
            }
            sym_line = false
        } else {
            let (mutable pc, mutable err_2) = get_pc(line_2)
            if err_2 != nil {
                curr_symbol = ""
                sym_line = true
                continue
            }
            pc = (pc - parent_sentinel) + child_sentinel
            if prev_symbol == "runtime.sigpanic" {
                pc += 1
            }
            if (g.pcs.length() == 0) and (curr_symbol == "runtime.systemstack_switch") {
                g.system = true
            }
            g.pcs = g.pcs.appending((pc as uintptr))
            prev_symbol = curr_symbol
            curr_symbol = ""
            sym_line = true
        }
    }
    if glist.length() == 0 {
        return (nil, nil)
    }
    let first_g = glist[0]
    if first_g.id == 0 {
        for g_1 in glist[1..] {
            if g_1.system and (g_1.pcs.length() > 0) {
                return (first_g.pcs.extend(g_1.pcs[1..]), nil)
            }
        }
    }
    return (first_g.pcs, nil)
}

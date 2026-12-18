// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module counter

import fmt
import runtime
import strings
import sync

// a StackCounter is the in-memory knowledge about a stack counter.
// StackCounters are more expensive to use than regular Counters,
// requiring, at a minimum, a call to runtime.Callers.
export struct StackCounter {
    name: string,
    depth: integer,
    file: &File_1,
    mu: sync::Mutex,
    stacks: [Stack],
}

struct Stack {
    pcs: [uintptr],
    counter: &Counter,
}

export function new_stack(name: string, depth: integer) -> &StackCounter {
    return &StackCounter { name: name, depth: depth, file: &default_file }
}

// Inc increments a stack counter. It computes the caller's stack and
// looks up the corresponding counter. It then increments that counter,
// creating it if necessary.
export function (mutable c: &StackCounter).inc() {
    let mutable pcs = ([uintptr])::with_length(c.depth)
    let n = runtime::callers(2, pcs)
    pcs = pcs[..<n]
    c.mu.lock()
    defer c.mu.unlock()
    let mutable ctr: &Counter = nil
    for s in c.stacks {
        if eq(s.pcs, pcs) {
            if s.counter != nil {
                ctr = s.counter
                break
            }
        }
    }
    if ctr == nil {
        ctr = &Counter { name_field: encode_stack(pcs, c.name), file: c.file }
        c.stacks = c.stacks.appending(Stack { pcs: pcs, counter: ctr })
    }
    ctr.inc()
}

// EncodeStack returns the name of the counter to
// use for the given stack of program counters.
// The name encodes the stack.
export function encode_stack(pcs: [uintptr], prefix: string) -> string {
    let mutable locs: [string] = nil
    let mutable last_import = ""
    let frs = runtime::callers_frames(pcs)
    loop {
        let (fr, more) = frs.next()
        let (mutable path, fname) = cut_last_dot(fr.function)
        if path == last_import {
            path = "\""
        } else {
            last_import = path
        }
        let mutable loc: string = ""
        if fr.func != nil {
            let (_, entry_line) = fr.func.file_line(fr.entry)
            loc = fmt::sprintf("%s.%s:%+d,+0x%x", path, fname, fr.line - entry_line, fr.pc - fr.entry)
        } else {
            loc = fmt::sprintf("%s.%s:=%d,+0x%x", path, fname, fr.line, fr.pc - fr.entry)
        }
        locs = locs.appending(loc)
        if not more {
            break
        }
    }
    let mutable name = prefix + "\n" + strings::join(locs, "\n")
    if name.length() > MAX_NAME_LEN {
        const BAD = "\ntruncated\n"
        name = name[..<MAX_NAME_LEN - BAD.length()] + BAD
    }
    return name
}

// DecodeStack expands the (compressed) stack encoded in the counter name.
export function decode_stack(ename: string) -> string {
    if not strings::contains(ename, "\n") {
        return ename
    }
    let mutable lines = strings::split(ename, "\n")
    let mutable last_path: string = ""
    for (i, line) in lines {
        let (path, rest) = cut_last_dot(line)
        if path.length() == 0 {
            continue
        }
        if (path.length() == 1) and (path[0] == '"') {
            lines[i] = last_path + rest
        } else {
            last_path = path + "."
        }
    }
    return strings::join(lines, "\n")
}

// input is <import path>.<function name>
// output is (import path, function name)
function cut_last_dot(x: string) -> (string, string) {
    let i = strings::last_index(x, ".")
    if i < 0 {
        return ("", x)
    }
    return (x[..<i], x[i + 1..])
}

// Names reports all the counter names associated with a StackCounter.
export function (c: &StackCounter).names() -> [string] {
    c.mu.lock()
    defer c.mu.unlock()
    let mutable names = ([string])::with_length(c.stacks.length())
    for (i, s) in c.stacks {
        names[i] = s.counter.name()
    }
    return names
}

// Counters returns the known Counters for a StackCounter.
// There may be more in the count file.
export function (c: &StackCounter).counters() -> [&Counter] {
    c.mu.lock()
    defer c.mu.unlock()
    let mutable counters = ([&Counter])::with_length(c.stacks.length())
    for (i, s) in c.stacks {
        counters[i] = s.counter
    }
    return counters
}

function eq(a: [uintptr], b: [uintptr]) -> boolean {
    if a.length() != b.length() {
        return false
    }
    for i in 0..<a.length() {
        if a[i] != b[i] {
            return false
        }
    }
    return true
}

// ReadStack reads the given stack counter.
// This is the implementation of
// golang.org/x/telemetry/counter/countertest.ReadStackCounter.
export function read_stack(c: &StackCounter) -> ({string: uint64}, Error) {
    let mutable ret = ({string: uint64})::new()
    for ctr in c.counters() {
        let (v, err) = read(ctr)
        if err != nil {
            return (nil, err)
        }
        ret[decode_stack(ctr.name())] = v
    }
    return (ret, nil)
}

// IsStackCounter reports whether the counter name is for a stack counter.
export function is_stack_counter(name: string) -> boolean {
    return strings::contains(name, "\n")
}

// Copyright 2017, The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build cmp_debug

module diff

import fmt
import strings
import sync
import time

const UPDATE_DELAY = 100 * time::MILLISECOND
const FINISH_DELAY = 500 * time::MILLISECOND
const ANSI_TERMINAL = true

let mutable debug: Debugger

struct Debugger {
    export sync::Mutex,
    p1: EditScript,
    p2: EditScript,
    fwd_path: &EditScript,
    rev_path: &EditScript,
    grid: [byte],
    lines: integer,
}

export function (mutable dbg: &Debugger).begin(nx: integer, ny: integer, f: EqualFunc, p1: &EditScript, p2: &EditScript) -> EqualFunc {
    dbg.lock()
    (dbg.fwd_path, dbg.rev_path) = (p1, p2)
    let top = "┌─" + strings::repeat("──", nx) + "┐\n"
    let row = "│ " + strings::repeat("· ", nx) + "│\n"
    let btm = "└─" + strings::repeat("──", nx) + "┘\n"
    dbg.grid = ((top + strings::repeat(row, ny) + btm) as [byte])
    dbg.lines = strings::count(dbg.string(), "\n")
    fmt::print(dbg)
    return function(ix: integer, iy: integer) -> Result {
        let mutable r: Result = Result {}
        _ = r
        let mutable cell = dbg.grid[top.length() + (iy * row.length())..]["│ ".length() + ("· ".length() * ix)..][..<"·".length()]
        for i in 0..<cell.length() {
            cell[i] = 0
        }
        {
            r = f(ix, iy)
            when {
                r.equal() => {
                    cell[0] = '\\'
                }
                r.similar() => {
                    cell[0] = 'X'
                }
                _ => {
                    cell[0] = '#'
                }
            }
        }
        return r
    }
}

export function (dbg: &Debugger).update() {
    dbg.print(UPDATE_DELAY)
}

export function (dbg: &Debugger).finish() {
    dbg.print(FINISH_DELAY)
    dbg.unlock()
}

export function (mutable dbg: &Debugger).string() -> string {
    (dbg.p1, dbg.p2) = (*dbg.fwd_path, dbg.p2[..<0])
    {
        let mutable i = (*dbg.rev_path).length() - 1
        while i >= 0 {
            dbg.p2 = dbg.p2.appending((*dbg.rev_path)[i])
            i -= 1
        }
    }
    return fmt::sprintf("%s[%v|%v]\n\n", dbg.grid, dbg.p1, dbg.p2)
}

function (dbg: &Debugger).print(d: time::Duration) {
    if ANSI_TERMINAL {
        fmt::printf("\x1b[%dA", dbg.lines)
    }
    fmt::print(dbg)
    time::sleep(d)
}

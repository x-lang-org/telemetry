// Copyright 2017, The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package diff implements an algorithm for producing edit-scripts.
// The edit-script is a sequence of operations needed to transform one list
// of symbols into another (or vice-versa). The edits allowed are insertions,
// deletions, and modifications. The summation of all edits is called the
// Levenshtein distance as this problem is well-known in computer science.
//
// This package prioritizes performance over accuracy. That is, the run time
// is more important than obtaining a minimal Levenshtein distance.

module diff

import math.rand
import time
import "github.com/google/go-cmp/cmp/internal/flags"

// EditType represents a single operation within an edit-script.
export type EditType = uint8

// Identity indicates that a symbol pair is identical in both list X and Y.
export const IDENTITY: EditType = 0
// UniqueX indicates that a symbol only exists in X and not Y.
export const UNIQUE_X: EditType = 1
// UniqueY indicates that a symbol only exists in Y and not X.
export const UNIQUE_Y: EditType = 2
// Modified indicates that a symbol pair is a modification of each other.
export const MODIFIED: EditType = 3

// EditScript represents the series of differences between two lists.
export type EditScript = [EditType]

// String returns a human-readable string representing the edit-script where
// Identity, UniqueX, UniqueY, and Modified are represented by the
// '.', 'X', 'Y', and 'M' characters, respectively.
export function (es: EditScript).string() -> string {
    let mutable b = ([byte])::with_length(es.length())
    for (i, e) in es {
        when e is {
            IDENTITY => {
                b[i] = '.'
            }
            UNIQUE_X => {
                b[i] = 'X'
            }
            UNIQUE_Y => {
                b[i] = 'Y'
            }
            MODIFIED => {
                b[i] = 'M'
            }
            _ => {
                panic("invalid edit-type")
            }
        }
    }
    return (b as string)
}

// stats returns a histogram of the number of each type of edit operation.
function (es: EditScript).stats() -> struct { export ni: integer `json:"NI" xml:"NI,xdefault"`, export nx: integer `json:"NX" xml:"NX,xdefault"`, export ny: integer `json:"NY" xml:"NY,xdefault"`, export nm: integer `json:"NM" xml:"NM,xdefault"` } {
    let mutable s: struct { export ni: integer `json:"NI" xml:"NI,xdefault"`, export nx: integer `json:"NX" xml:"NX,xdefault"`, export ny: integer `json:"NY" xml:"NY,xdefault"`, export nm: integer `json:"NM" xml:"NM,xdefault"` } = struct { export ni: integer `json:"NI" xml:"NI,xdefault"`, export nx: integer `json:"NX" xml:"NX,xdefault"`, export ny: integer `json:"NY" xml:"NY,xdefault"`, export nm: integer `json:"NM" xml:"NM,xdefault"` } {}
    _ = s
    for e in es {
        when e is {
            IDENTITY => {
                s.ni += 1
            }
            UNIQUE_X => {
                s.nx += 1
            }
            UNIQUE_Y => {
                s.ny += 1
            }
            MODIFIED => {
                s.nm += 1
            }
            _ => {
                panic("invalid edit-type")
            }
        }
    }
    return s
}

// Dist is the Levenshtein distance and is guaranteed to be 0 if and only if
// lists X and Y are equal.
export function (es: EditScript).dist() -> integer {
    return es.length() - es.stats().ni
}

// LenX is the length of the X list.
export function (es: EditScript).len_x() -> integer {
    return es.length() - es.stats().ny
}

// LenY is the length of the Y list.
export function (es: EditScript).len_y() -> integer {
    return es.length() - es.stats().nx
}

// EqualFunc reports whether the symbols at indexes ix and iy are equal.
// When called by Difference, the index is guaranteed to be within nx and ny.
export type EqualFunc = (ix: integer, iy: integer) -> Result

// Result is the result of comparison.
// NumSame is the number of sub-elements that are equal.
// NumDiff is the number of sub-elements that are not equal.
export struct Result {
    export num_same: integer `json:"NumSame" xml:"NumSame,xdefault"`,
    export num_diff: integer `json:"NumDiff" xml:"NumDiff,xdefault"`,
}

// BoolResult returns a Result that is either Equal or not Equal.
export function bool_result(b: boolean) -> Result {
    if b {
        return Result { num_same: 1 }
    } else {
        return Result { num_diff: 2 }
    }
}

// Equal indicates whether the symbols are equal. Two symbols are equal
// if and only if NumDiff == 0. If Equal, then they are also Similar.
export function (r: Result).equal() -> boolean {
    return r.num_diff == 0
}

// Similar indicates whether two symbols are similar and may be represented
// by using the Modified type. As a special case, we consider binary comparisons
// (i.e., those that return Result{1, 0} or Result{0, 1}) to be similar.
//
// The exact ratio of NumSame to NumDiff to determine similarity may change.
export function (r: Result).similar() -> boolean {
    return (r.num_same + 1) >= r.num_diff
}

let rand_bool = rand::new(rand::new_source(time::now().unix())).intn(2) == 0

// Difference reports whether two lists of lengths nx and ny are equal
// given the definition of equality provided as f.
//
// This function returns an edit-script, which is a sequence of operations
// needed to convert one list into the other. The following invariants for
// the edit-script are maintained:
//   - eq == (es.Dist()==0)
//   - nx == es.LenX()
//   - ny == es.LenY()
//
// This algorithm is not guaranteed to be an optimal solution (i.e., one that
// produces an edit-script with a minimal Levenshtein distance). This algorithm
// favors performance over optimality. The exact output is not guaranteed to
// be stable and may change over time.
export function difference(nx: integer, ny: integer, mutable f: EqualFunc) -> EditScript {
    let fwd_path = Path { dir: +1, Point: Point { x: 0, y: 0 }, es: make(EditScript, 0, (nx + ny) / 2) }
    let mutable rev_path = Path { dir: -1, Point: Point { x: nx, y: ny }, es: make(EditScript, 0) }
    let mutable fwd_frontier = fwd_path.Point
    let mutable rev_frontier = rev_path.Point
    let mutable search_budget = 4 * (nx + ny)
    f = debug.begin(nx, ny, f, &fwd_path.es, &rev_path.es)
    if flags::deterministic or rand_bool {
        jump 'forward_search
    } else {
        jump 'reverse_search
    }
    label 'forward_search:
    {
        if (fwd_frontier.x >= rev_frontier.x) or (fwd_frontier.y >= rev_frontier.y) or (search_budget == 0) {
            jump 'finish_search
        }
        {
            let (mutable stop1, mutable stop2, mutable i) = (false, false, 0)
            while not (stop1 and stop2) and (search_budget > 0) {
                let z = zigzag(i)
                let p = Point { x: fwd_frontier.x + z, y: fwd_frontier.y - z }
                when {
                    ((p.x >= rev_path.x) or (p.y < fwd_path.y)) => {
                        stop1 = true
                    }
                    ((p.y >= rev_path.y) or (p.x < fwd_path.x)) => {
                        stop2 = true
                    }
                    f(p.x, p.y).equal() => {
                        fwd_path.connect(p, f)
                        fwd_path.append(IDENTITY)
                        while (fwd_path.x < rev_path.x) and (fwd_path.y < rev_path.y) {
                            if not f(fwd_path.x, fwd_path.y).equal() {
                                break
                            }
                            fwd_path.append(IDENTITY)
                        }
                        fwd_frontier = fwd_path.Point
                        (stop1, stop2) = (true, true)
                    }
                    _ => {
                        search_budget -= 1
                    }
                }
                debug.update()
                i += 1
            }
        }
        if (rev_path.x - fwd_frontier.x) >= (rev_path.y - fwd_frontier.y) {
            fwd_frontier.x += 1
        } else {
            fwd_frontier.y += 1
        }
        jump 'reverse_search
    }
    label 'reverse_search:
    {
        if (fwd_frontier.x >= rev_frontier.x) or (fwd_frontier.y >= rev_frontier.y) or (search_budget == 0) {
            jump 'finish_search
        }
        {
            let (mutable stop1_1, mutable stop2_1, mutable i_1) = (false, false, 0)
            while not (stop1_1 and stop2_1) and (search_budget > 0) {
                let z_1 = zigzag(i_1)
                let p_1 = Point { x: rev_frontier.x - z_1, y: rev_frontier.y + z_1 }
                when {
                    ((fwd_path.x >= p_1.x) or (rev_path.y < p_1.y)) => {
                        stop1_1 = true
                    }
                    ((fwd_path.y >= p_1.y) or (rev_path.x < p_1.x)) => {
                        stop2_1 = true
                    }
                    f(p_1.x - 1, p_1.y - 1).equal() => {
                        rev_path.connect(p_1, f)
                        rev_path.append(IDENTITY)
                        while (fwd_path.x < rev_path.x) and (fwd_path.y < rev_path.y) {
                            if not f(rev_path.x - 1, rev_path.y - 1).equal() {
                                break
                            }
                            rev_path.append(IDENTITY)
                        }
                        rev_frontier = rev_path.Point
                        (stop1_1, stop2_1) = (true, true)
                    }
                    _ => {
                        search_budget -= 1
                    }
                }
                debug.update()
                i_1 += 1
            }
        }
        if (rev_frontier.x - fwd_path.x) >= (rev_frontier.y - fwd_path.y) {
            rev_frontier.x -= 1
        } else {
            rev_frontier.y -= 1
        }
        jump 'forward_search
    }
    label 'finish_search:
    fwd_path.connect(rev_path.Point, f)
    {
        let mutable i_2 = rev_path.es.length() - 1
        while i_2 >= 0 {
            let t = rev_path.es[i_2]
            rev_path.es = rev_path.es[..<i_2]
            fwd_path.append(t)
            i_2 -= 1
        }
    }
    debug.finish()
    return fwd_path.es
}

struct Path {
    dir: integer,
    private Point,
    es: EditScript,
}

// connect appends any necessary Identity, Modified, UniqueX, or UniqueY types
// to the edit-script to connect p.point to dst.
function (p: &Path).connect(dst: Point, f: EqualFunc) {
    if p.dir > 0 {
        while (dst.x > p.x) and (dst.y > p.y) {
            {
                let r = f(p.x, p.y)
                when {
                    r.equal() => {
                        p.append(IDENTITY)
                    }
                    r.similar() => {
                        p.append(MODIFIED)
                    }
                    ((dst.x - p.x) >= (dst.y - p.y)) => {
                        p.append(UNIQUE_X)
                    }
                    _ => {
                        p.append(UNIQUE_Y)
                    }
                }
            }
        }
        while dst.x > p.x {
            p.append(UNIQUE_X)
        }
        while dst.y > p.y {
            p.append(UNIQUE_Y)
        }
    } else {
        while (p.x > dst.x) and (p.y > dst.y) {
            {
                let r_1 = f(p.x - 1, p.y - 1)
                when {
                    r_1.equal() => {
                        p.append(IDENTITY)
                    }
                    r_1.similar() => {
                        p.append(MODIFIED)
                    }
                    ((p.y - dst.y) >= (p.x - dst.x)) => {
                        p.append(UNIQUE_Y)
                    }
                    _ => {
                        p.append(UNIQUE_X)
                    }
                }
            }
        }
        while p.x > dst.x {
            p.append(UNIQUE_X)
        }
        while p.y > dst.y {
            p.append(UNIQUE_Y)
        }
    }
}

function (mutable p: &Path).append(t: EditType) {
    p.es = p.es.appending(t)
    when t is {
        IDENTITY | MODIFIED => {
            p.add(p.dir, p.dir)
        }
        UNIQUE_X => {
            p.add(p.dir, 0)
        }
        UNIQUE_Y => {
            p.add(0, p.dir)
        }
    }
    debug.update()
}

struct Point {
    export x: integer `json:"X" xml:"X,xdefault"`,
    export y: integer `json:"Y" xml:"Y,xdefault"`,
}

function (mutable p: &Point).add(dx: integer, dy: integer) {
    p.x += dx
    p.y += dy
}

// zigzag maps a consecutive sequence of integers to a zig-zag sequence.
//
//	[0 1 2 3 4 5 ...] => [0 -1 +1 -2 +2 ...]
function zigzag(mutable x: integer) -> integer {
    if (x & 1) != 0 {
        x = ~x
    }
    return x >> 1
}

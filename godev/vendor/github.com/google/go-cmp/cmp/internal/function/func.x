// Copyright 2017, The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package function provides functionality for identifying function types.

module function

import reflect
import regexp
import runtime
import strings

type FuncType = integer

const _: FuncType = 0
const TB_FUNC: FuncType = 1
const TTB_FUNC: FuncType = 2
const TTI_FUNC: FuncType = 3
const TRB_FUNC: FuncType = 4
const TIB_FUNC: FuncType = 5
const TR_FUNC: FuncType = 6
export const EQUAL = TTB_FUNC
export const EQUAL_ASSIGNABLE = TIB_FUNC
export const TRANSFORMER = TR_FUNC
export const VALUE_FILTER = TTB_FUNC
export const LESS = TTB_FUNC
export const COMPARE = TTI_FUNC
export const VALUE_PREDICATE = TB_FUNC
export const KEY_VALUE_PREDICATE = TRB_FUNC

let bool_type = reflect::type_of(true)

let int_type = reflect::type_of(0)

// IsType reports whether the reflect.Type is of the specified function type.
export function is_type(t: reflect::Type, ft: FuncType) -> boolean {
    if (t == nil) or (t.kind() != reflect::FUNC) or t.is_variadic() {
        return false
    }
    let (ni, no) = (t.num_in(), t.num_out())
    when ft is {
        TB_FUNC => {
            if (ni == 1) and (no == 1) and (t.out(0) == bool_type) {
                return true
            }
        }
        TTB_FUNC => {
            if (ni == 2) and (no == 1) and (t.in(0) == t.in(1)) and (t.out(0) == bool_type) {
                return true
            }
        }
        TTI_FUNC => {
            if (ni == 2) and (no == 1) and (t.in(0) == t.in(1)) and (t.out(0) == int_type) {
                return true
            }
        }
        TRB_FUNC => {
            if (ni == 2) and (no == 1) and (t.out(0) == bool_type) {
                return true
            }
        }
        TIB_FUNC => {
            if (ni == 2) and (no == 1) and t.in(0).assignable_to(t.in(1)) and (t.out(0) == bool_type) {
                return true
            }
        }
        TR_FUNC => {
            if (ni == 1) and (no == 1) {
                return true
            }
        }
    }
    return false
}

let last_ident_rx = regexp::must_compile("[_\\p{L}][_\\p{L}\\p{N}]*$")

// NameOf returns the name of the function value.
export function name_of(v: reflect::Value) -> string {
    let fnc = runtime::func_for_pc(v.pointer())
    if fnc == nil {
        return "<unknown>"
    }
    let mutable full_name = fnc.name()
    full_name = strings::trim_suffix(full_name, "-fm")
    let mutable name: string = ""
    while full_name.length() > 0 {
        let in_paren = strings::has_suffix(full_name, ")")
        full_name = strings::trim_suffix(full_name, ")")
        let s = last_ident_rx.find_string(full_name)
        if s == "" {
            break
        }
        name = s + "." + name
        full_name = strings::trim_suffix(full_name, s)
        {
            let i = strings::last_index_byte(full_name, '(')
            if in_paren and (i >= 0) {
                full_name = full_name[..<i]
            }
        }
        full_name = strings::trim_suffix(full_name, ".")
    }
    return strings::trim_suffix(name, ".")
}

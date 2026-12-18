// Copyright 2017, The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module value

import fmt
import math
import reflect
import sort

// SortKeys sorts a list of map keys, deduplicating keys if necessary.
// The type of each value must be comparable.
export function sort_keys(vs: [reflect::Value]) -> [reflect::Value] {
    if vs.length() == 0 {
        return vs
    }
    sort::slice_stable(vs, function(i: integer, j: integer) -> boolean {
        return is_less(vs[i], vs[j])
    })
    let mutable vs2 = vs[..<1]
    for v in vs[1..] {
        if is_less(vs2[vs2.length() - 1], v) {
            vs2 = vs2.appending(v)
        }
    }
    return vs2
}

// isLess is a generic function for sorting arbitrary map keys.
// The inputs must be of the same type and must be comparable.
function is_less(x: reflect::Value, y: reflect::Value) -> boolean {
    when x.type().kind() is {
        reflect::BOOL => {
            return not x.bool() and y.bool()
        }
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return x.int() < y.int()
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            return x.uint() < y.uint()
        }
        reflect::FLOAT32 | reflect::FLOAT64 => {
            let (fx, fy) = (x.float(), y.float())
            return (fx < fy) or (math::is_nan(fx) and not math::is_nan(fy))
        }
        reflect::COMPLEX64 | reflect::COMPLEX128 => {
            let (cx, cy) = (x.complex(), y.complex())
            let (rx, ix, ry, iy) = (real(cx), imag(cx), real(cy), imag(cy))
            if (rx == ry) or (math::is_nan(rx) and math::is_nan(ry)) {
                return (ix < iy) or (math::is_nan(ix) and not math::is_nan(iy))
            }
            return (rx < ry) or (math::is_nan(rx) and not math::is_nan(ry))
        }
        reflect::PTR | reflect::UNSAFE_POINTER | reflect::CHAN => {
            return x.pointer() < y.pointer()
        }
        reflect::STRING => {
            return x.string() < y.string()
        }
        reflect::ARRAY => {
            {
                let mutable i = 0
                while i < x.len() {
                    if is_less(x.index(i), y.index(i)) {
                        return true
                    }
                    if is_less(y.index(i), x.index(i)) {
                        return false
                    }
                    i += 1
                }
            }
            return false
        }
        reflect::STRUCT => {
            {
                let mutable i_1 = 0
                while i_1 < x.num_field() {
                    if is_less(x.field(i_1), y.field(i_1)) {
                        return true
                    }
                    if is_less(y.field(i_1), x.field(i_1)) {
                        return false
                    }
                    i_1 += 1
                }
            }
            return false
        }
        reflect::INTERFACE => {
            let (vx, vy) = (x.elem(), y.elem())
            if not vx.is_valid() or not vy.is_valid() {
                return not vx.is_valid() and vy.is_valid()
            }
            let (tx, ty) = (vx.type(), vy.type())
            if tx == ty {
                return is_less(x.elem(), y.elem())
            }
            if tx.kind() != ty.kind() {
                return vx.kind() < vy.kind()
            }
            if tx.string() != ty.string() {
                return tx.string() < ty.string()
            }
            if tx.pkg_path() != ty.pkg_path() {
                return tx.pkg_path() < ty.pkg_path()
            }
            return reflect::value_of(vx.type()).pointer() < reflect::value_of(vy.type()).pointer()
        }
        _ => {
            panic(fmt::sprintf("%T is not comparable", x.type()))
        }
    }
}

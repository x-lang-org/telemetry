// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

/*
Package attribute provide several helper functions for some commonly used
logic of processing attributes.
*/

module attribute

import reflect

// sliceElem is the exact set of element types stored in attribute slice values.
// Using a closed set prevents accidental instantiations for unsupported types.
interface SliceElem extends boolean | int64 | float | string {}

// SliceValue converts a slice into an array with the same elements.
export function slice_value<T: SliceElem>(v: [T]) -> any {
    when v.length() is {
        0 => {
            return ([T; 0])::zero()
        }
        1 => {
            return ([T; 1]) { v[0] }
        }
        2 => {
            return ([T; 2]) { v[0], v[1] }
        }
        3 => {
            return ([T; 3]) { v[0], v[1], v[2] }
        }
    }
    return slice_value_reflect(v)
}

// AsSlice converts an array into a slice with the same elements.
export function as_slice<T: SliceElem>(v: any) -> [T] {
    when v is {
        [T; 0] => {
            return ([T])::with_length(0)
        }
        [T; 1] as a => {
            return ([T]) { a[0] }
        }
        [T; 2] as a => {
            return ([T]) { a[0], a[1] }
        }
        [T; 3] as a => {
            return ([T]) { a[0], a[1], a[2] }
        }
    }
    return as_slice_reflect<T>(v)
}

function slice_value_reflect<T: SliceElem>(v: [T]) -> any {
    let cp = reflect::new(reflect::array_of(v.length(), reflect::type_for<T>())).elem()
    reflect::copy(cp, reflect::value_of(v))
    return cp.interface()
}

function as_slice_reflect<T: SliceElem>(v: any) -> [T] {
    let rv = reflect::value_of(v)
    if not rv.is_valid() or (rv.kind() != reflect::ARRAY) or (rv.type().elem() != reflect::type_for<T>()) {
        return nil
    }
    let cpy = ([T])::with_length(rv.len())
    if cpy.length() > 0 {
        _ = reflect::copy(reflect::value_of(cpy), rv)
    }
    return cpy
}

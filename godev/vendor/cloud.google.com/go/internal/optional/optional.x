// Copyright 2016 Google LLC
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

// Package optional provides versions of primitive types that can
// be nil. These are useful in methods that update some of an API object's
// fields.

module optional

import fmt
import strings
import time

export interface Bool {}
// String is either a string or nil.
export interface StringValue {}
// Int is either an int or nil.
export interface Int {}
// Uint is either a uint or nil.
export interface Uint {}
// Float64 is either a float64 or nil.
export interface Float64 {}
// Duration is either a time.Duration or nil.
export interface Duration {}

// ToBool returns its argument as a bool.
// It panics if its argument is nil or not a bool.
export function to_bool(v: Bool) -> boolean {
    let (x, ok) = try_as<boolean>(v)
    if not ok {
        do_panic("Bool", v)
    }
    return x
}

// ToString returns its argument as a string.
// It panics if its argument is nil or not a string.
export function to_string(v: StringValue) -> string {
    let (x, ok) = try_as<string>(v)
    if not ok {
        do_panic("String", v)
    }
    return x
}

// ToInt returns its argument as an int.
// It panics if its argument is nil or not an int.
export function to_int(v: Int) -> integer {
    let (x, ok) = try_as<integer>(v)
    if not ok {
        do_panic("Int", v)
    }
    return x
}

// ToUint returns its argument as a uint.
// It panics if its argument is nil or not a uint.
export function to_uint(v: Uint) -> uint {
    let (x, ok) = try_as<uint>(v)
    if not ok {
        do_panic("Uint", v)
    }
    return x
}

// ToFloat64 returns its argument as a float64.
// It panics if its argument is nil or not a float64.
export function to_float64(v: Float64) -> float {
    let (x, ok) = try_as<float>(v)
    if not ok {
        do_panic("Float64", v)
    }
    return x
}

// ToDuration returns its argument as a time.Duration.
// It panics if its argument is nil or not a time.Duration.
export function to_duration(v: Duration) -> time::Duration {
    let (x, ok) = try_as<time::Duration>(v)
    if not ok {
        do_panic("Duration", v)
    }
    return x
}

function do_panic(cap_type: string, v: any) {
    panic(fmt::sprintf("optional.%s value should be %s, got %T", cap_type, strings::to_lower(cap_type), v))
}

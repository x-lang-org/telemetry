// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module attribute

import fmt
import reflect
import "go.opentelemetry.io/otel/attribute/internal/xxhash"

// Type identifiers. These identifiers are hashed before the value of the
// corresponding type. This is done to distinguish values that are hashed with
// the same value representation (e.g. `int64(1)` and `true`, []int64{0} and
// int64(0)).
//
// These are all 8 byte length strings converted to a uint64 representation. A
// uint64 is used instead of the string directly as an optimization, it avoids
// the for loop in [xxhash] which adds minor overhead.
const BOOL_ID: uint64 = 7953749933313450591
const INT64_ID: uint64 = 7592915492740740150
const FLOAT64_ID: uint64 = 7376742710626956342
const STRING_ID: uint64 = 6874584755375207263
const BOOL_SLICE_ID: uint64 = 6875993255270243167
const INT64_SLICE_ID: uint64 = 3762322556277578591
const FLOAT64_SLICE_ID: uint64 = 7308324551835016539
const STRING_SLICE_ID: uint64 = 7453010373645655387
const BYTE_SLICE_ID: uint64 = 6874028470941080415
const SLICE_ID: uint64 = 7883494272577650031
const MAP_ID: uint64 = 6872316492666199903
const EMPTY_ID: uint64 = 7305809155345288421

// hashKVs returns a new xxHash64 hash of kvs.
function hash_k_vs(kvs: [KeyValue]) -> uint64 {
    let mutable h = xxhash::new()
    for kv in kvs {
        h = hash_kv(h, kv)
    }
    let sum = h.sum64()
    const REMAPPED_ZERO_HASH: uint64 = 1
    if (sum == 0) and (kvs.length() > 0) {
        return REMAPPED_ZERO_HASH
    }
    return sum
}

// hashKV returns the xxHash64 hash of kv with h as the base.
function hash_kv(mutable h: xxhash::Hash, kv: KeyValue) -> xxhash::Hash {
    h = h.string((kv.key as string))
    return hash_value(h, kv.value)
}

function hash_value(mutable h: xxhash::Hash, v: Value) -> xxhash::Hash {
    when v.type() is {
        BOOL => {
            h = h.uint64(BOOL_ID)
            h = h.uint64(v.numeric)
        }
        INT64 => {
            h = h.uint64(INT64_ID)
            h = h.uint64(v.numeric)
        }
        FLOAT64 => {
            h = h.uint64(FLOAT64_ID)
            h = h.uint64(v.numeric)
        }
        STRING => {
            h = h.uint64(STRING_ID)
            h = h.string(v.stringly)
        }
        BOOLSLICE => {
            h = h.uint64(BOOL_SLICE_ID)
            when v.slice is {
                [boolean; 0] => {
                }
                [boolean; 1] as vals => {
                    h = h.bool(vals[0])
                }
                [boolean; 2] as vals => {
                    h = h.bool(vals[0])
                    h = h.bool(vals[1])
                }
                [boolean; 3] as vals => {
                    h = h.bool(vals[0])
                    h = h.bool(vals[1])
                    h = h.bool(vals[2])
                }
                _ => {
                    let rv = reflect::value_of(v.slice)
                    {
                        let mutable i = 0
                        while i < rv.len() {
                            h = h.bool(rv.index(i).bool())
                            i += 1
                        }
                    }
                }
            }
        }
        INT64_SLICE => {
            h = h.uint64(INT64_SLICE_ID)
            when v.slice is {
                [int64; 0] => {
                }
                [int64; 1] as vals_1 => {
                    h = h.int64(vals_1[0])
                }
                [int64; 2] as vals_1 => {
                    h = h.int64(vals_1[0])
                    h = h.int64(vals_1[1])
                }
                [int64; 3] as vals_1 => {
                    h = h.int64(vals_1[0])
                    h = h.int64(vals_1[1])
                    h = h.int64(vals_1[2])
                }
                _ => {
                    let rv_1 = reflect::value_of(v.slice)
                    {
                        let mutable i_1 = 0
                        while i_1 < rv_1.len() {
                            h = h.int64(rv_1.index(i_1).int())
                            i_1 += 1
                        }
                    }
                }
            }
        }
        FLOAT64_SLICE => {
            h = h.uint64(FLOAT64_SLICE_ID)
            when v.slice is {
                [float; 0] => {
                }
                [float; 1] as vals_2 => {
                    h = h.float64(vals_2[0])
                }
                [float; 2] as vals_2 => {
                    h = h.float64(vals_2[0])
                    h = h.float64(vals_2[1])
                }
                [float; 3] as vals_2 => {
                    h = h.float64(vals_2[0])
                    h = h.float64(vals_2[1])
                    h = h.float64(vals_2[2])
                }
                _ => {
                    let rv_2 = reflect::value_of(v.slice)
                    {
                        let mutable i_2 = 0
                        while i_2 < rv_2.len() {
                            h = h.float64(rv_2.index(i_2).float())
                            i_2 += 1
                        }
                    }
                }
            }
        }
        STRINGSLICE => {
            h = h.uint64(STRING_SLICE_ID)
            when v.slice is {
                [string; 0] => {
                }
                [string; 1] as vals_3 => {
                    h = h.string(vals_3[0])
                }
                [string; 2] as vals_3 => {
                    h = h.string(vals_3[0])
                    h = h.string(vals_3[1])
                }
                [string; 3] as vals_3 => {
                    h = h.string(vals_3[0])
                    h = h.string(vals_3[1])
                    h = h.string(vals_3[2])
                }
                _ => {
                    let rv_3 = reflect::value_of(v.slice)
                    {
                        let mutable i_3 = 0
                        while i_3 < rv_3.len() {
                            h = h.string(rv_3.index(i_3).string())
                            i_3 += 1
                        }
                    }
                }
            }
        }
        BYTESLICE => {
            h = h.uint64(BYTE_SLICE_ID)
            h = h.string(v.stringly)
        }
        SLICE => {
            h = h.uint64(SLICE_ID)
            when v.slice is {
                [Value; 0] => {
                }
                [Value; 1] as vals_4 => {
                    h = hash_value(h, vals_4[0])
                }
                [Value; 2] as vals_4 => {
                    h = hash_value(h, vals_4[0])
                    h = hash_value(h, vals_4[1])
                }
                [Value; 3] as vals_4 => {
                    h = hash_value(h, vals_4[0])
                    h = hash_value(h, vals_4[1])
                    h = hash_value(h, vals_4[2])
                }
                [Value; 4] as vals_4 => {
                    h = hash_value(h, vals_4[0])
                    h = hash_value(h, vals_4[1])
                    h = hash_value(h, vals_4[2])
                    h = hash_value(h, vals_4[3])
                }
                [Value; 5] as vals_4 => {
                    h = hash_value(h, vals_4[0])
                    h = hash_value(h, vals_4[1])
                    h = hash_value(h, vals_4[2])
                    h = hash_value(h, vals_4[3])
                    h = hash_value(h, vals_4[4])
                }
                _ => {
                    let rv_4 = reflect::value_of(v.slice)
                    {
                        let mutable i_4 = 0
                        while i_4 < rv_4.len() {
                            h = hash_value(h, assert_as<Value>(rv_4.index(i_4).interface()))
                            i_4 += 1
                        }
                    }
                }
            }
        }
        MAP => {
            h = h.uint64(MAP_ID)
            when v.slice is {
                [KeyValue; 0] => {
                }
                [KeyValue; 1] as vals_5 => {
                    h = h.string((vals_5[0].key as string))
                    h = hash_value(h, vals_5[0].value)
                }
                [KeyValue; 2] as vals_5 => {
                    h = h.string((vals_5[0].key as string))
                    h = hash_value(h, vals_5[0].value)
                    h = h.string((vals_5[1].key as string))
                    h = hash_value(h, vals_5[1].value)
                }
                [KeyValue; 3] as vals_5 => {
                    h = h.string((vals_5[0].key as string))
                    h = hash_value(h, vals_5[0].value)
                    h = h.string((vals_5[1].key as string))
                    h = hash_value(h, vals_5[1].value)
                    h = h.string((vals_5[2].key as string))
                    h = hash_value(h, vals_5[2].value)
                }
                [KeyValue; 4] as vals_5 => {
                    h = h.string((vals_5[0].key as string))
                    h = hash_value(h, vals_5[0].value)
                    h = h.string((vals_5[1].key as string))
                    h = hash_value(h, vals_5[1].value)
                    h = h.string((vals_5[2].key as string))
                    h = hash_value(h, vals_5[2].value)
                    h = h.string((vals_5[3].key as string))
                    h = hash_value(h, vals_5[3].value)
                }
                [KeyValue; 5] as vals_5 => {
                    h = h.string((vals_5[0].key as string))
                    h = hash_value(h, vals_5[0].value)
                    h = h.string((vals_5[1].key as string))
                    h = hash_value(h, vals_5[1].value)
                    h = h.string((vals_5[2].key as string))
                    h = hash_value(h, vals_5[2].value)
                    h = h.string((vals_5[3].key as string))
                    h = hash_value(h, vals_5[3].value)
                    h = h.string((vals_5[4].key as string))
                    h = hash_value(h, vals_5[4].value)
                }
                _ => {
                    let rv_5 = reflect::value_of(v.slice)
                    {
                        let mutable i_5 = 0
                        while i_5 < rv_5.len() {
                            let kv = assert_as<KeyValue>(rv_5.index(i_5).interface())
                            h = h.string((kv.key as string))
                            h = hash_value(h, kv.value)
                            i_5 += 1
                        }
                    }
                }
            }
        }
        EMPTY => {
            h = h.uint64(EMPTY_ID)
        }
        _ => {
            let val = v.as_interface()
            let msg = fmt::sprintf("unknown value type: %[1]v (%[1]T)", val)
            panic(msg)
        }
    }
    return h
}

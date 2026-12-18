// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module telemetry

import encoding.json
import strconv

// protoInt64 represents the protobuf encoding of integers which can be either
// strings or integers.
type ProtoInt64 = int64

// Int64 returns the protoInt64 as an int64.
export function (i: &ProtoInt64).int64() -> int64 {
    return ((*i) as int64)
}

// UnmarshalJSON decodes both strings and integers.
export function (i: &ProtoInt64).unmarshal_json(data: [byte]) -> Error {
    if data[0] == '"' {
        let str: string = ""
        {
            let err = json::unmarshal(data, &str)
            if err != nil {
                return err
            }
        }
        let (parsed_int, err_1) = strconv::parse_int(str, 10, 64)
        if err_1 != nil {
            return err_1
        }
        *i = (parsed_int as ProtoInt64)
    } else {
        let parsed_int_1: int64 = 0
        {
            let err_2 = json::unmarshal(data, &parsed_int_1)
            if err_2 != nil {
                return err_2
            }
        }
        *i = (parsed_int_1 as ProtoInt64)
    }
    return nil
}

// protoUint64 represents the protobuf encoding of integers which can be either
// strings or integers.
type ProtoUint64 = uint64

// Uint64 returns the protoUint64 as a uint64.
export function (i: &ProtoUint64).uint64() -> uint64 {
    return ((*i) as uint64)
}

// UnmarshalJSON decodes both strings and integers.
export function (i: &ProtoUint64).unmarshal_json(data: [byte]) -> Error {
    if data[0] == '"' {
        let str: string = ""
        {
            let err = json::unmarshal(data, &str)
            if err != nil {
                return err
            }
        }
        let (parsed_uint, err_1) = strconv::parse_uint(str, 10, 64)
        if err_1 != nil {
            return err_1
        }
        *i = (parsed_uint as ProtoUint64)
    } else {
        let parsed_uint_1: uint64 = 0
        {
            let err_2 = json::unmarshal(data, &parsed_uint_1)
            if err_2 != nil {
                return err_2
            }
        }
        *i = (parsed_uint_1 as ProtoUint64)
    }
    return nil
}

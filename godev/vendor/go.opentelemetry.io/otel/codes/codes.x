// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module codes

import encoding.json
import errors
import fmt
import strconv

// Unset is the default status code.
export const UNSET: Code = 0
// Error indicates the operation contains an error.
//
// NOTE: The error code in OTLP is 2.
// The value of this enum is only relevant to the internals
// of the Go SDK.
export const ERROR: Code = 1
// Ok indicates operation has been validated by an Application developers
// or Operator to have completed successfully, or contain no error.
//
// NOTE: The Ok code in OTLP is 1.
// The value of this enum is only relevant to the internals
// of the Go SDK.
export const OK: Code = 2
const MAX_CODE = 3

// Code is an 32-bit representation of a status state.
export type Code = uint32

let code_to_str = ({Code: string}) { UNSET: "Unset", ERROR: "Error", OK: "Ok" }

let str_to_code = ({string: Code}) { "\"Unset\"": UNSET, "\"Error\"": ERROR, "\"Ok\"": OK }

// String returns the Code as a string.
export function (c: Code).string() -> string {
    return code_to_str[c]
}

// UnmarshalJSON unmarshals b into the Code.
//
// This is based on the functionality in the gRPC codes package:
// https://github.com/grpc/grpc-go/blob/bb64fee312b46ebee26be43364a7a966033521b1/codes/codes.go#L218-L244
export function (c: &Code).unmarshal_json(b: [byte]) -> Error {
    if (b as string) == "null" {
        return nil
    }
    if c == nil {
        return errors::new("nil receiver passed to UnmarshalJSON")
    }
    let x: any = nil
    {
        let err = json::unmarshal(b, &x)
        if err != nil {
            return err
        }
    }
    when x is {
        string => {
            {
                let (jc, ok) = str_to_code[(b as string)]
                if ok {
                    *c = jc
                    return nil
                }
            }
            return fmt::errorf("invalid code: %q", (b as string))
        }
        float => {
            {
                let (ci, err_1) = strconv::parse_uint((b as string), 10, 32)
                if err_1 == nil {
                    if ci >= MAX_CODE {
                        return fmt::errorf("invalid code: %d", ci)
                    }
                    *c = (ci as Code)
                    return nil
                }
            }
            return fmt::errorf("invalid code: %q", (b as string))
        }
        _ => {
            return fmt::errorf("invalid code: %q", (b as string))
        }
    }
}

// MarshalJSON returns c as the JSON encoding of c.
export function (c: &Code).marshal_json() -> ([byte], Error) {
    if c == nil {
        return (("null" as [byte]), nil)
    }
    let (str, ok) = code_to_str[*c]
    if not ok {
        return (nil, fmt::errorf("invalid code: %d", *c))
    }
    return (fmt::appendf(nil, "%q", str), nil)
}

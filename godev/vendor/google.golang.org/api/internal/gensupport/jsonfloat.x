// Copyright 2016 Google LLC.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module gensupport

import encoding.json
import errors
import fmt
import math

// JSONFloat64 is a float64 that supports proper unmarshaling of special float
// values in JSON, according to
// https://developers.google.com/protocol-buffers/docs/proto3#json. Although
// that is a proto-to-JSON spec, it applies to all Google APIs.
//
// The jsonpb package
// (https://github.com/golang/protobuf/blob/master/jsonpb/jsonpb.go) has
// similar functionality, but only for direct translation from proto messages
// to JSON.
export type JSONFloat64 = float

export function (f: &JSONFloat64).unmarshal_json(data: [byte]) -> Error {
    let mutable ff: float = 0.0
    {
        let err = json::unmarshal(data, &ff)
        if err == nil {
            *f = (ff as JSONFloat64)
            return nil
        }
    }
    let s: string = ""
    {
        let err_1 = json::unmarshal(data, &s)
        if err_1 == nil {
            when s is {
                "NaN" => {
                    ff = math::nan()
                }
                "Infinity" => {
                    ff = math::inf(1)
                }
                "-Infinity" => {
                    ff = math::inf(-1)
                }
                _ => {
                    return fmt::errorf("google.golang.org/api/internal: bad float string %q", s)
                }
            }
            *f = (ff as JSONFloat64)
            return nil
        }
    }
    return errors::new("google.golang.org/api/internal: data not float or string")
}

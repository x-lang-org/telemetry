/*
 *
 * Copyright 2021 gRPC authors.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

// Package pretty defines helper functions to pretty-print structs for logging.

module pretty

import bytes
import encoding.json
import fmt
import "google.golang.org/protobuf/encoding/protojson"
import "google.golang.org/protobuf/protoadapt"

const JSON_INDENT = "  "

// ToJSON marshals the input into a json string.
//
// If marshal fails, it falls back to fmt.Sprintf("%+v").
export function to_json(mutable e: any) -> string {
    {
        let (ee, ok) = try_as<protoadapt::MessageV1>(e)
        if ok {
            e = protoadapt::message_v2_of(ee)
        }
    }
    {
        let (ee_1, ok_1) = try_as<protoadapt::MessageV2>(e)
        if ok_1 {
            let mm = protojson::MarshalOptions { indent: JSON_INDENT, multiline: true }
            let (ret, err) = mm.marshal(ee_1)
            if err != nil {
                return fmt::sprintf("%+v", ee_1)
            }
            return (ret as string)
        }
    }
    let (ret_1, err_1) = json::marshal_indent(e, "", JSON_INDENT)
    if err_1 != nil {
        return fmt::sprintf("%+v", e)
    }
    return (ret_1 as string)
}

// FormatJSON formats the input json bytes with indentation.
//
// If Indent fails, it returns the unchanged input as string.
export function format_json(b: [byte]) -> string {
    let out: bytes::Buffer = bytes::Buffer {}
    let err = json::indent(&out, b, "", JSON_INDENT)
    if err != nil {
        return (b as string)
    }
    return out.string()
}

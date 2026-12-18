// Copyright 2017 Google LLC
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

module internal

import fmt
import "google.golang.org/api/googleapi"
import "google.golang.org/grpc/status"

// Annotate prepends msg to the error message in err, attempting
// to preserve other information in err, like an error code.
//
// Annotate panics if err is nil.
//
// Annotate knows about these error types:
// - "google.golang.org/grpc/status".Status
// - "google.golang.org/api/googleapi".Error
// If the error is not one of these types, Annotate behaves
// like
//
//	fmt.Errorf("%s: %v", msg, err)
export function annotate(err: Error, msg: string) -> Error {
    if err == nil {
        panic("Annotate called with nil")
    }
    {
        let (s, ok) = status::from_error(err)
        if ok {
            let mutable p = s.proto()
            p.message = msg + ": " + p.message
            return status::error_proto(p)
        }
    }
    {
        let (mutable g, ok_1) = try_as<&googleapi::ErrorValue>(err)
        if ok_1 {
            g.message = msg + ": " + g.message
            return g
        }
    }
    return fmt::errorf("%s: %v", msg, err)
}

// Annotatef uses format and args to format a string, then calls Annotate.
export function annotatef(err: Error, format: string, args: [any]...) -> Error {
    return annotate(err, fmt::sprintf(format, args...))
}

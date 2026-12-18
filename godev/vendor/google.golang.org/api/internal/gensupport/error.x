// Copyright 2022 Google LLC. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module gensupport

import errors
import "github.com/googleapis/gax-go/v2/apierror"
import "google.golang.org/api/googleapi"

// WrapError creates an [apierror.APIError] from err, wraps it in err, and
// returns err. If err is not a [googleapi.Error] (or a
// [google.golang.org/grpc/status.Status]), it returns err without modification.
export function wrap_error(err: Error) -> Error {
    let herr: &googleapi::ErrorValue = nil
    let (api_error, ok) = apierror::parse_error(err, false)
    if ok and errors::as(err, &herr) {
        herr.wrap(api_error)
    }
    return err
}

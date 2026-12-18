// Code generated from semantic convention specification. DO NOT EDIT.

// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module semconv

import errors
import fmt
import reflect
import "go.opentelemetry.io/otel/attribute"

// ErrorType returns an [attribute.KeyValue] identifying the error type of err.
//
// If err is nil, the returned attribute has the default value
// [ErrorTypeOther].
//
// If err or one of the errors in its chain has the method
//
//	ErrorType() string
//
// the returned attribute has that method's return value. If multiple errors in
// the chain implement this method, the value from the first match found by
// [errors.As] is used. Otherwise, the returned attribute has a value derived
// from the concrete type of err after unwrapping any wrappers created with
// [fmt.Errorf].
//
// The key of the returned attribute is [ErrorTypeKey].
export function error_type(err: Error) -> attribute::KeyValue {
    if err == nil {
        return error_type_other
    }
    return ERROR_TYPE_KEY.string(error_type_1(err))
}

function error_type_1(err: Error) -> string {
    let mutable s: string = ""
    {
        let (et, ok) = try_as<interface { function error_type() -> string }>(err)
        if ok {
            s = et.error_type()
        } else {
            let et_1: interface { function error_type() -> string } = nil
            if errors::as(err, &et_1) {
                s = et_1.error_type()
            }
        }
    }
    if s == "" {
        let t = reflect::type_of(unwrap_fmt_wrapped(err))
        let (pkg, name) = (t.pkg_path(), t.name())
        if (pkg != "") and (name != "") {
            s = pkg + "." + name
        } else {
            s = t.string()
        }
    }
    return s
}

let fmt_wrap_error_type = reflect::type_of(fmt::errorf("wrapped: %w", errors::new("err")))

function unwrap_fmt_wrapped(mutable err: Error) -> Error {
    while reflect::type_of(err) == fmt_wrap_error_type {
        let u = errors::unwrap(err)
        if u == nil {
            return err
        }
        err = u
    }
    return err
}

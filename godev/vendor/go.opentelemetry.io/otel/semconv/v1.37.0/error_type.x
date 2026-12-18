// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module semconv

import reflect
import "go.opentelemetry.io/otel/attribute"

// ErrorType returns an [attribute.KeyValue] identifying the error type of err.
//
// If err is nil, the returned attribute has the default value
// [ErrorTypeOther].
//
// If err's type has the method
//
//	ErrorType() string
//
// then the returned attribute has the value of err.ErrorType(). Otherwise, the
// returned attribute has a value derived from the concrete type of err.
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
        }
    }
    if s == "" {
        let t = reflect::type_of(err)
        let (pkg, name) = (t.pkg_path(), t.name())
        if (pkg != "") and (name != "") {
            s = pkg + "." + name
        } else {
            s = t.string()
        }
    }
    return s
}

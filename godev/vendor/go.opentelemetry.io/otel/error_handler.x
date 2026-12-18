// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module otel

// ErrorHandler handles irremediable events.
export interface ErrorHandler {
    function handle(Error)
}

// ErrorHandlerFunc is a convenience adapter to allow the use of a function
// as an ErrorHandler.
export type ErrorHandlerFunc = (Error) -> unit

let _: ErrorHandler = (nil as ErrorHandlerFunc)

// Handle handles the irremediable error by calling the ErrorHandlerFunc itself.
export function (f: ErrorHandlerFunc).handle(err: Error) {
    f(err)
}

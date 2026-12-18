// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

// Package errorhandler provides the global error handler for OpenTelemetry.
//
// This package has no OTel dependencies, allowing it to be imported by any
// package in the module without creating import cycles.

module errorhandler

import errors
import log
import sync
import sync.atomic

// ErrorHandler handles irremediable events.
export interface ErrorHandler {
    function handle(Error)
}

export struct ErrDelegator {
    delegate: atomic::Pointer<ErrorHandler>,
}

// Compile-time check that delegator implements ErrorHandler.
let _: ErrorHandler = (nil as (&ErrDelegator))

export function (d: &ErrDelegator).handle(err: Error) {
    {
        let eh = d.delegate.load()
        if eh != nil {
            (*eh).handle(err)
            return
        }
    }
    log::print(err)
}

// setDelegate sets the ErrorHandler delegate.
function (d: &ErrDelegator).set_delegate(eh: ErrorHandler) {
    d.delegate.store(&eh)
}

struct ErrorHandlerHolder {
    eh: ErrorHandler,
}

let global_error_handler = default_error_handler()
let mutable delegate_error_handler_once: sync::Once

// GetErrorHandler returns the global ErrorHandler instance.
//
// The default ErrorHandler instance returned will log all errors to STDERR
// until an override ErrorHandler is set with SetErrorHandler. All
// ErrorHandler returned prior to this will automatically forward errors to
// the set instance instead of logging.
//
// Subsequent calls to SetErrorHandler after the first will not forward errors
// to the new ErrorHandler for prior returned instances.
export function get_error_handler() -> ErrorHandler {
    return assert_as<ErrorHandlerHolder>(global_error_handler.load()).eh
}

// SetErrorHandler sets the global ErrorHandler to h.
//
// The first time this is called all ErrorHandler previously returned from
// GetErrorHandler will send errors to h instead of the default logging
// ErrorHandler. Subsequent calls will set the global ErrorHandler, but not
// delegate errors to h.
export function set_error_handler(h: ErrorHandler) {
    let current = get_error_handler()
    {
        let (_, c_ok) = try_as<&ErrDelegator>(current)
        if c_ok {
            {
                let (_, eh_ok) = try_as<&ErrDelegator>(h)
                if eh_ok and (current == h) {
                    log::print(errors::new("no ErrorHandler delegate configured"), " ErrorHandler remains its current value.")
                    return
                }
            }
        }
    }
    delegate_error_handler_once.do(function() {
        {
            let (def, ok) = try_as<&ErrDelegator>(current)
            if ok {
                def.set_delegate(h)
            }
        }
    })
    global_error_handler.store(ErrorHandlerHolder { eh: h })
}

function default_error_handler() -> &atomic::Value {
    let v = &atomic::Value {}
    v.store(ErrorHandlerHolder { eh: &ErrDelegator {} })
    return v
}

// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module global

import log
import os
import sync.atomic
import "github.com/go-logr/logr"
import "github.com/go-logr/stdr"

// globalLogger holds a reference to the [logr.Logger] used within
// go.opentelemetry.io/otel.
//
// The default logger uses stdr which is backed by the standard `log.Logger`
// interface. This logger will only show messages at the Error Level.
let global_logger = function() -> &atomic::Pointer<logr::Logger> {
    let l = stdr::new(log::new(os::stderr, "", log::LSTD_FLAGS | log::LSHORTFILE))
    let p = &atomic::Pointer<logr::Logger> {}
    p.store(&l)
    return p
}()

// SetLogger sets the global Logger to l.
//
// To see Warn messages use a logger with `l.V(1).Enabled() == true`
// To see Info messages use a logger with `l.V(4).Enabled() == true`
// To see Debug messages use a logger with `l.V(8).Enabled() == true`.
export function set_logger(l: logr::Logger) {
    global_logger.store(&l)
}

// GetLogger returns the global logger.
export function get_logger() -> logr::Logger {
    return *global_logger.load()
}

// Info prints messages about the general state of the API or SDK.
// This should usually be less than 5 messages a minute.
export function info(msg: string, keys_and_values: [any]...) {
    get_logger().v(4).info(msg, keys_and_values...)
}

// Error prints messages about exceptional states of the API or SDK.
export function error_val(err: Error, msg: string, keys_and_values: [any]...) {
    get_logger().error(err, msg, keys_and_values...)
}

// Debug prints messages about all internal changes in the API or SDK.
export function debug(msg: string, keys_and_values: [any]...) {
    get_logger().v(8).info(msg, keys_and_values...)
}

// Warn prints messages about warnings in the API or SDK.
// Not an error but is likely more important than an informational event.
export function warn(msg: string, keys_and_values: [any]...) {
    get_logger().v(1).info(msg, keys_and_values...)
}

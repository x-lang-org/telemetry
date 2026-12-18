// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module otel

import "github.com/go-logr/logr"
import "go.opentelemetry.io/otel/internal/global"

// SetLogger configures the logger used internally to opentelemetry.
export function set_logger(logger: logr::Logger) {
    global::set_logger(logger)
}

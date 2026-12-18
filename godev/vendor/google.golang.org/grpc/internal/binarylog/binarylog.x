/*
 *
 * Copyright 2018 gRPC authors.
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

// Package binarylog implementation binary logging as defined in
// https://github.com/grpc/proposal/blob/master/A16-binary-logging.md.

module binarylog

import fmt
import os
import "google.golang.org/grpc/grpclog"
import "google.golang.org/grpc/internal/grpcutil"

let grpclog_logger = grpclog::component("binarylog")

// Logger specifies MethodLoggers for method names with a Log call that
// takes a context.
//
// This is used in the 1.0 release of gcp/observability, and thus must not be
// deleted or changed.
export interface Logger {
    function get_method_logger(method_name: string) -> MethodLogger
}

// binLogger is the global binary logger for the binary. One of this should be
// built at init time from the configuration (environment variable or flags).
//
// It is used to get a MethodLogger for each individual method.
let mutable bin_logger: Logger

// SetLogger sets the binary logger.
//
// Only call this at init time.
export function set_logger(l: Logger) {
    bin_logger = l
}

// GetLogger gets the binary logger.
//
// Only call this at init time.
export function get_logger() -> Logger {
    return bin_logger
}

// GetMethodLogger returns the MethodLogger for the given methodName.
//
// methodName should be in the format of "/service/method".
//
// Each MethodLogger returned by this method is a new instance. This is to
// generate sequence id within the call.
export function get_method_logger(method_name: string) -> MethodLogger {
    if bin_logger == nil {
        return nil
    }
    return bin_logger.get_method_logger(method_name)
}

function init() {
    const ENV_STR = "GRPC_BINARY_LOG_FILTER"
    let config_str = os::getenv(ENV_STR)
    bin_logger = new_logger_from_config_string(config_str)
}

// MethodLoggerConfig contains the setting for logging behavior of a method
// logger. Currently, it contains the max length of header and message.
export struct MethodLoggerConfig {
    export header: uint64 `json:"Header" xml:"Header,xdefault"`,
    export message: uint64 `json:"Message" xml:"Message,xdefault"`,
}

// LoggerConfig contains the config for loggers to create method loggers.
export struct LoggerConfig {
    export all: &MethodLoggerConfig `json:"All" xml:"All,xdefault"`,
    export services: {string: &MethodLoggerConfig} `json:"Services" xml:"Services,xdefault"`,
    export methods: {string: &MethodLoggerConfig} `json:"Methods" xml:"Methods,xdefault"`,
    export blacklist: {string: struct {}} `json:"Blacklist" xml:"Blacklist,xdefault"`,
}

struct Logger_1 {
    config: LoggerConfig,
}

// NewLoggerFromConfig builds a logger with the given LoggerConfig.
export function new_logger_from_config(config: LoggerConfig) -> Logger {
    return &Logger_1 { config: config }
}

// newEmptyLogger creates an empty logger. The map fields need to be filled in
// using the set* functions.
function new_empty_logger() -> &Logger_1 {
    return &Logger_1 {}
}

// Set method logger for "*".
function (mutable l: &Logger_1).set_default_method_logger(ml: &MethodLoggerConfig) -> Error {
    if l.config.all != nil {
        return fmt::errorf("conflicting global rules found")
    }
    l.config.all = ml
    return nil
}

// Set method logger for "service/*".
//
// New MethodLogger with same service overrides the old one.
function (mutable l: &Logger_1).set_service_method_logger(service: string, ml: &MethodLoggerConfig) -> Error {
    {
        let (_, ok) = l.config.services[service]
        if ok {
            return fmt::errorf("conflicting service rules for service %v found", service)
        }
    }
    if l.config.services == nil {
        l.config.services = ({string: &MethodLoggerConfig})::new()
    }
    l.config.services[service] = ml
    return nil
}

// Set method logger for "service/method".
//
// New MethodLogger with same method overrides the old one.
function (mutable l: &Logger_1).set_method_method_logger(method: string, ml: &MethodLoggerConfig) -> Error {
    {
        let (_, ok) = l.config.blacklist[method]
        if ok {
            return fmt::errorf("conflicting blacklist rules for method %v found", method)
        }
    }
    {
        let (_, ok_1) = l.config.methods[method]
        if ok_1 {
            return fmt::errorf("conflicting method rules for method %v found", method)
        }
    }
    if l.config.methods == nil {
        l.config.methods = ({string: &MethodLoggerConfig})::new()
    }
    l.config.methods[method] = ml
    return nil
}

// Set blacklist method for "-service/method".
function (mutable l: &Logger_1).set_blacklist(method: string) -> Error {
    {
        let (_, ok) = l.config.blacklist[method]
        if ok {
            return fmt::errorf("conflicting blacklist rules for method %v found", method)
        }
    }
    {
        let (_, ok_1) = l.config.methods[method]
        if ok_1 {
            return fmt::errorf("conflicting method rules for method %v found", method)
        }
    }
    if l.config.blacklist == nil {
        l.config.blacklist = ({string: struct {}})::new()
    }
    l.config.blacklist[method] = struct {} {}
    return nil
}

// getMethodLogger returns the MethodLogger for the given methodName.
//
// methodName should be in the format of "/service/method".
//
// Each MethodLogger returned by this method is a new instance. This is to
// generate sequence id within the call.
export function (l: &Logger_1).get_method_logger(method_name: string) -> MethodLogger {
    let (s, m, err) = grpcutil::parse_method(method_name)
    if err != nil {
        grpclog_logger.infof("binarylogging: failed to parse %q: %v", method_name, err)
        return nil
    }
    {
        let (ml, ok) = l.config.methods[s + "/" + m]
        if ok {
            return new_truncating_method_logger(ml.header, ml.message)
        }
    }
    {
        let (_, ok_1) = l.config.blacklist[s + "/" + m]
        if ok_1 {
            return nil
        }
    }
    {
        let (ml_1, ok_2) = l.config.services[s]
        if ok_2 {
            return new_truncating_method_logger(ml_1.header, ml_1.message)
        }
    }
    if l.config.all == nil {
        return nil
    }
    return new_truncating_method_logger(l.config.all.header, l.config.all.message)
}

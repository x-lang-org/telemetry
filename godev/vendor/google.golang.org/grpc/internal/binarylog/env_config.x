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

module binarylog

import errors
import fmt
import regexp
import strconv
import strings

// NewLoggerFromConfigString reads the string and build a logger. It can be used
// to build a new logger and assign it to binarylog.Logger.
//
// Example filter config strings:
//   - "" Nothing will be logged
//   - "*" All headers and messages will be fully logged.
//   - "*{h}" Only headers will be logged.
//   - "*{m:256}" Only the first 256 bytes of each message will be logged.
//   - "Foo/*" Logs every method in service Foo
//   - "Foo/*,-Foo/Bar" Logs every method in service Foo except method /Foo/Bar
//   - "Foo/*,Foo/Bar{m:256}" Logs the first 256 bytes of each message in method
//     /Foo/Bar, logs all headers and messages in every other method in service
//     Foo.
//
// If two configs exist for one certain method or service, the one specified
// later overrides the previous config.
export function new_logger_from_config_string(s: string) -> Logger {
    if s == "" {
        return nil
    }
    let l = new_empty_logger()
    let methods = strings::split(s, ",")
    for method in methods {
        {
            let err = l.fill_method_logger_with_config_string(method)
            if err != nil {
                grpclog_logger.warningf("failed to parse binary log config: %v", err)
                return nil
            }
        }
    }
    return l
}

// fillMethodLoggerWithConfigString parses config, creates TruncatingMethodLogger and adds
// it to the right map in the logger.
function (l: &Logger_1).fill_method_logger_with_config_string(config: string) -> Error {
    if config == "" {
        return errors::new("empty string is not a valid method binary logging config")
    }
    if config[0] == '-' {
        let (s, m, suffix, mutable err) = parse_method_config_and_suffix(config[1..])
        if err != nil {
            return fmt::errorf("invalid config: %q, %v", config, err)
        }
        if m == "*" {
            return fmt::errorf("invalid config: %q, %v", config, "* not allowed in blacklist config")
        }
        if suffix != "" {
            return fmt::errorf("invalid config: %q, %v", config, "header/message limit not allowed in blacklist config")
        }
        {
            let mutable err_1 = l.set_blacklist(s + "/" + m)
            if err_1 != nil {
                return fmt::errorf("invalid config: %v", err_1)
            }
        }
        return nil
    }
    if config[0] == '*' {
        let (hdr, msg, mutable err_2) = parse_header_message_length_config(config[1..])
        if err_2 != nil {
            return fmt::errorf("invalid config: %q, %v", config, err_2)
        }
        {
            let mutable err_3 = l.set_default_method_logger(&MethodLoggerConfig { header: hdr, message: msg })
            if err_3 != nil {
                return fmt::errorf("invalid config: %v", err_3)
            }
        }
        return nil
    }
    let (s_1, m_1, suffix_1, mutable err_4) = parse_method_config_and_suffix(config)
    if err_4 != nil {
        return fmt::errorf("invalid config: %q, %v", config, err_4)
    }
    let (hdr_1, msg_1, _tmp) = parse_header_message_length_config(suffix_1)
    err_4 = _tmp
    if err_4 != nil {
        return fmt::errorf("invalid header/message length config: %q, %v", suffix_1, err_4)
    }
    if m_1 == "*" {
        {
            let mutable err_5 = l.set_service_method_logger(s_1, &MethodLoggerConfig { header: hdr_1, message: msg_1 })
            if err_5 != nil {
                return fmt::errorf("invalid config: %v", err_5)
            }
        }
    } else {
        {
            let mutable err_6 = l.set_method_method_logger(s_1 + "/" + m_1, &MethodLoggerConfig { header: hdr_1, message: msg_1 })
            if err_6 != nil {
                return fmt::errorf("invalid config: %v", err_6)
            }
        }
    }
    return nil
}

// TODO: this const is only used by env_config now. But could be useful for
// other config. Move to binarylog.go if necessary.
const MAX_U_INT = ~(0 as uint64)
// For "p.s/m" plus any suffix. Suffix will be parsed again. See test for
// expected output.
const LONG_METHOD_CONFIG_REGEXP_STR = "^([\\w./]+)/((?:\\w+)|[*])(.+)?$"
// For suffix from above, "{h:123,m:123}". See test for expected output.
const OPTIONAL_LENGTH_REGEXP_STR = "(?::(\\d+))?"
const HEADER_CONFIG_REGEXP_STR = "^{h" + OPTIONAL_LENGTH_REGEXP_STR + "}$"
const MESSAGE_CONFIG_REGEXP_STR = "^{m" + OPTIONAL_LENGTH_REGEXP_STR + "}$"
const HEADER_MESSAGE_CONFIG_REGEXP_STR = "^{h" + OPTIONAL_LENGTH_REGEXP_STR + ";m" + OPTIONAL_LENGTH_REGEXP_STR + "}$"

let long_method_config_regexp = regexp::must_compile(LONG_METHOD_CONFIG_REGEXP_STR)
let header_config_regexp = regexp::must_compile(HEADER_CONFIG_REGEXP_STR)
let message_config_regexp = regexp::must_compile(MESSAGE_CONFIG_REGEXP_STR)
let header_message_config_regexp = regexp::must_compile(HEADER_MESSAGE_CONFIG_REGEXP_STR)

// Turn "service/method{h;m}" into "service", "method", "{h;m}".
function parse_method_config_and_suffix(c: string) -> (string, string, string, Error) {
    let mutable service: string = ""
    _ = service
    let mutable method: string = ""
    _ = method
    let mutable suffix: string = ""
    _ = suffix
    let match = long_method_config_regexp.find_string_submatch(c)
    if match == nil {
        return ("", "", "", fmt::errorf("%q contains invalid substring", c))
    }
    service = match[1]
    method = match[2]
    suffix = match[3]
    return (service, method, suffix, nil)
}

// Turn "{h:123;m:345}" into 123, 345.
//
// Return maxUInt if length is unspecified.
function parse_header_message_length_config(c: string) -> (uint64, uint64, Error) {
    let mutable hdr_len_str: uint64 = 0
    _ = hdr_len_str
    let mutable msg_len_str: uint64 = 0
    _ = msg_len_str
    let mutable err: Error = nil
    _ = err
    if c == "" {
        return (MAX_U_INT, MAX_U_INT, nil)
    }
    {
        let match = header_config_regexp.find_string_submatch(c)
        if match != nil {
            {
                let s = match[1]
                if s != "" {
                    (hdr_len_str, err) = strconv::parse_uint(s, 10, 64)
                    if err != nil {
                        return (0, 0, fmt::errorf("failed to convert %q to uint", s))
                    }
                    return (hdr_len_str, 0, nil)
                }
            }
            return (MAX_U_INT, 0, nil)
        }
    }
    {
        let match_1 = message_config_regexp.find_string_submatch(c)
        if match_1 != nil {
            {
                let s_1 = match_1[1]
                if s_1 != "" {
                    (msg_len_str, err) = strconv::parse_uint(s_1, 10, 64)
                    if err != nil {
                        return (0, 0, fmt::errorf("failed to convert %q to uint", s_1))
                    }
                    return (0, msg_len_str, nil)
                }
            }
            return (0, MAX_U_INT, nil)
        }
    }
    {
        let match_2 = header_message_config_regexp.find_string_submatch(c)
        if match_2 != nil {
            hdr_len_str = MAX_U_INT
            msg_len_str = MAX_U_INT
            {
                let s_2 = match_2[1]
                if s_2 != "" {
                    (hdr_len_str, err) = strconv::parse_uint(s_2, 10, 64)
                    if err != nil {
                        return (0, 0, fmt::errorf("failed to convert %q to uint", s_2))
                    }
                }
            }
            {
                let s_3 = match_2[2]
                if s_3 != "" {
                    (msg_len_str, err) = strconv::parse_uint(s_3, 10, 64)
                    if err != nil {
                        return (0, 0, fmt::errorf("failed to convert %q to uint", s_3))
                    }
                }
            }
            return (hdr_len_str, msg_len_str, nil)
        }
    }
    return (0, 0, fmt::errorf("%q contains invalid substring", c))
}

// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module externalaccount

import bytes
import context
import encoding.json
import errors
import fmt
import io
import os
import os.exec
import regexp
import strings
import time

let service_account_impersonation_re = regexp::must_compile("https://iamcredentials\\..+/v1/projects/-/serviceAccounts/(.*@.*):generateAccessToken")

const EXECUTABLE_SUPPORTED_MAX_VERSION = 1
const DEFAULT_TIMEOUT = 30 * time::SECOND
const TIMEOUT_MINIMUM = 5 * time::SECOND
const TIMEOUT_MAXIMUM = 120 * time::SECOND
const EXECUTABLE_SOURCE = "response"
const OUTPUT_FILE_SOURCE = "output file"

struct NonCacheableError {
    message: string,
}

export function (nce: NonCacheableError).error() -> string {
    return nce.message
}

function missing_field_error(source: string, field: string) -> Error {
    return fmt::errorf("oauth2/google/externalaccount: %v missing `%q` field", source, field)
}

function json_parsing_error(source: string, data: string) -> Error {
    return fmt::errorf("oauth2/google/externalaccount: unable to parse %v\nResponse: %v", source, data)
}

function malformed_failure_error() -> Error {
    return NonCacheableError { message: "oauth2/google/externalaccount: response must include `error` and `message` fields when unsuccessful" }
}

function user_defined_error(code: string, message: string) -> Error {
    return NonCacheableError { message: fmt::sprintf("oauth2/google/externalaccount: response contains unsuccessful response: (%v) %v", code, message) }
}

function unsupported_version_error(source: string, version_1: integer) -> Error {
    return fmt::errorf("oauth2/google/externalaccount: %v contains unsupported version: %v", source, version_1)
}

function token_expired_error() -> Error {
    return NonCacheableError { message: "oauth2/google/externalaccount: the token returned by the executable is expired" }
}

function token_type_error(source: string) -> Error {
    return fmt::errorf("oauth2/google/externalaccount: %v contains unsupported token type", source)
}

function exit_code_error(exit_code: integer) -> Error {
    return fmt::errorf("oauth2/google/externalaccount: executable command failed with exit code %v", exit_code)
}

function executable_error(err: Error) -> Error {
    return fmt::errorf("oauth2/google/externalaccount: executable command failed: %v", err)
}

function executables_disallowed_error() -> Error {
    return errors::new("oauth2/google/externalaccount: executables need to be explicitly allowed (set GOOGLE_EXTERNAL_ACCOUNT_ALLOW_EXECUTABLES to '1') to run")
}

function timeout_range_error() -> Error {
    return errors::new("oauth2/google/externalaccount: invalid `timeout_millis` field — executable timeout must be between 5 and 120 seconds")
}

function command_missing_error() -> Error {
    return errors::new("oauth2/google/externalaccount: missing `command` field — executable command must be provided")
}

interface Environment {
    private function existing_env() -> [string]
    private function getenv(string) -> string
    private function run(ctx: context::Context, command: string, env: [string]) -> ([byte], Error)
    private function now() -> time::Time
}

struct RuntimeEnvironment {
}

function (r: RuntimeEnvironment).existing_env() -> [string] {
    return os::environ()
}

function (r: RuntimeEnvironment).getenv(key: string) -> string {
    return os::getenv(key)
}

function (r: RuntimeEnvironment).now() -> time::Time {
    return time::now().utc()
}

function (r: RuntimeEnvironment).run(ctx: context::Context, command: string, env: [string]) -> ([byte], Error) {
    let split_command = strings::fields(command)
    let mutable cmd = exec::command_context(ctx, split_command[0], split_command[1..]...)
    cmd.env = env
    let stdout: bytes::Buffer = bytes::Buffer {}
    let stderr: bytes::Buffer = bytes::Buffer {}
    cmd.stdout = &stdout
    cmd.stderr = &stderr
    {
        let err = cmd.run()
        if err != nil {
            if ctx.err() == context::deadline_exceeded {
                return (nil, context::deadline_exceeded)
            }
            {
                let (exit_error, ok) = try_as<&exec::ExitError>(err)
                if ok {
                    return (nil, exit_code_error(exit_error.exit_code()))
                }
            }
            return (nil, executable_error(err))
        }
    }
    let bytes_stdout = bytes::trim_space(stdout.bytes())
    if bytes_stdout.length() > 0 {
        return (bytes_stdout, nil)
    }
    return (bytes::trim_space(stderr.bytes()), nil)
}

struct ExecutableCredentialSource {
    export command: string `json:"Command" xml:"Command,xdefault"`,
    export timeout: time::Duration `json:"Timeout" xml:"Timeout,xdefault"`,
    export output_file: string `json:"OutputFile" xml:"OutputFile,xdefault"`,
    ctx: context::Context,
    config: &Config,
    env: Environment,
}

// CreateExecutableCredential creates an executableCredentialSource given an ExecutableConfig.
// It also performs defaulting and type conversions.
function create_executable_credential(ctx: context::Context, ec: &ExecutableConfig, config: &Config) -> (ExecutableCredentialSource, Error) {
    if ec.command == "" {
        return (ExecutableCredentialSource {}, command_missing_error())
    }
    let mutable result = ExecutableCredentialSource {}
    result.command = ec.command
    if ec.timeout_millis == nil {
        result.timeout = DEFAULT_TIMEOUT
    } else {
        result.timeout = ((*ec.timeout_millis) as time::Duration) * time::MILLISECOND
        if (result.timeout < TIMEOUT_MINIMUM) or (result.timeout > TIMEOUT_MAXIMUM) {
            return (ExecutableCredentialSource {}, timeout_range_error())
        }
    }
    result.output_file = ec.output_file
    result.ctx = ctx
    result.config = config
    result.env = RuntimeEnvironment {}
    return (result, nil)
}

struct ExecutableResponse {
    export version: integer `json:"version,omitempty" xml:"Version,xdefault"`,
    export success: &boolean `json:"success,omitempty" xml:"Success,xdefault"`,
    export token_type: string `json:"token_type,omitempty" xml:"TokenType,xdefault"`,
    export expiration_time: int64 `json:"expiration_time,omitempty" xml:"ExpirationTime,xdefault"`,
    export id_token: string `json:"id_token,omitempty" xml:"IdToken,xdefault"`,
    export saml_response: string `json:"saml_response,omitempty" xml:"SamlResponse,xdefault"`,
    export code: string `json:"code,omitempty" xml:"Code,xdefault"`,
    export message: string `json:"message,omitempty" xml:"Message,xdefault"`,
}

function (cs: ExecutableCredentialSource).parse_subject_token_from_source(response: [byte], source: string, now_1: int64) -> (string, Error) {
    let result: ExecutableResponse = ExecutableResponse {}
    {
        let err = json::unmarshal(response, &result)
        if err != nil {
            return ("", json_parsing_error(source, (response as string)))
        }
    }
    if result.version == 0 {
        return ("", missing_field_error(source, "version"))
    }
    if result.success == nil {
        return ("", missing_field_error(source, "success"))
    }
    if not *result.success {
        if (result.code == "") or (result.message == "") {
            return ("", malformed_failure_error())
        }
        return ("", user_defined_error(result.code, result.message))
    }
    if (result.version > EXECUTABLE_SUPPORTED_MAX_VERSION) or (result.version < 0) {
        return ("", unsupported_version_error(source, result.version))
    }
    if (result.expiration_time == 0) and (cs.output_file != "") {
        return ("", missing_field_error(source, "expiration_time"))
    }
    if result.token_type == "" {
        return ("", missing_field_error(source, "token_type"))
    }
    if (result.expiration_time != 0) and (result.expiration_time < now_1) {
        return ("", token_expired_error())
    }
    if (result.token_type == "urn:ietf:params:oauth:token-type:jwt") or (result.token_type == "urn:ietf:params:oauth:token-type:id_token") {
        if result.id_token == "" {
            return ("", missing_field_error(source, "id_token"))
        }
        return (result.id_token, nil)
    }
    if result.token_type == "urn:ietf:params:oauth:token-type:saml2" {
        if result.saml_response == "" {
            return ("", missing_field_error(source, "saml_response"))
        }
        return (result.saml_response, nil)
    }
    return ("", token_type_error(source))
}

function (cs: ExecutableCredentialSource).credential_source_type() -> string {
    return "executable"
}

function (cs: ExecutableCredentialSource).subject_token_1() -> (string, Error) {
    {
        let (token, err) = cs.get_token_from_output_file()
        if (token != "") or (err != nil) {
            return (token, err)
        }
    }
    return cs.get_token_from_executable_command()
}

function (cs: ExecutableCredentialSource).get_token_from_output_file() -> (string, Error) {
    let mutable token: string = ""
    let mutable err: Error = nil
    function() {
        if cs.output_file == "" {
            (token, err) = ("", nil)
            return
        }
        let (file, _tmp) = os::open(cs.output_file)
        err = _tmp
        if err != nil {
            (token, err) = ("", nil)
            return
        }
        defer file.close()
        let (data, _tmp_1) = io::read_all(io::limit_reader(file, 1 << 20))
        err = _tmp_1
        if (err != nil) or (data.length() == 0) {
            (token, err) = ("", nil)
            return
        }
        (token, err) = cs.parse_subject_token_from_source(data, OUTPUT_FILE_SOURCE, cs.env.now().unix())
        if err != nil {
            {
                let (_, ok) = try_as<NonCacheableError>(err)
                if ok {
                    (token, err) = ("", nil)
                    return
                }
            }
            (token, err) = ("", err)
            return
        }
        (token, err) = (token, nil)
        return
    }()
    return (token, err)
}

function (cs: ExecutableCredentialSource).executable_environment() -> [string] {
    let mutable result = cs.env.existing_env()
    result = result.appending(fmt::sprintf("GOOGLE_EXTERNAL_ACCOUNT_AUDIENCE=%v", cs.config.audience))
    result = result.appending(fmt::sprintf("GOOGLE_EXTERNAL_ACCOUNT_TOKEN_TYPE=%v", cs.config.subject_token_type))
    result = result.appending("GOOGLE_EXTERNAL_ACCOUNT_INTERACTIVE=0")
    if cs.config.service_account_impersonation_url != "" {
        let matches = service_account_impersonation_re.find_string_submatch(cs.config.service_account_impersonation_url)
        if matches != nil {
            result = result.appending(fmt::sprintf("GOOGLE_EXTERNAL_ACCOUNT_IMPERSONATED_EMAIL=%v", matches[1]))
        }
    }
    if cs.output_file != "" {
        result = result.appending(fmt::sprintf("GOOGLE_EXTERNAL_ACCOUNT_OUTPUT_FILE=%v", cs.output_file))
    }
    return result
}

function (cs: ExecutableCredentialSource).get_token_from_executable_command() -> (string, Error) {
    if cs.env.getenv("GOOGLE_EXTERNAL_ACCOUNT_ALLOW_EXECUTABLES") != "1" {
        return ("", executables_disallowed_error())
    }
    let (ctx, cancel) = context::with_deadline(cs.ctx, cs.env.now().add(cs.timeout))
    defer cancel()
    let (output, err) = cs.env.run(ctx, cs.command, cs.executable_environment())
    if err != nil {
        return ("", err)
    }
    return cs.parse_subject_token_from_source(output, EXECUTABLE_SOURCE, cs.env.now().unix())
}

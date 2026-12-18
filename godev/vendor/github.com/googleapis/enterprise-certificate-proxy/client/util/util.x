// Copyright 2022 Google LLC.
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     https://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

// Package util provides helper functions for the client.

module util

import encoding.json
import errors
import io
import os
import os.user
import path.filepath
import runtime
import strings

const CONFIG_FILE_NAME = "certificate_config.json"

// EnterpriseCertificateConfig contains parameters for initializing signer.
export struct EnterpriseCertificateConfig {
    export libs: Libs `json:"libs" xml:"Libs,xdefault"`,
}

// Libs specifies the locations of helper libraries.
export struct Libs {
    export ecp: string `json:"ecp" xml:"ECP,xdefault"`,
}

// ErrConfigUnavailable is a sentinel error that indicates ECP config is unavailable,
// possibly due to entire config missing or missing binary path.
export let err_config_unavailable = errors::new("Config is unavailable")

// LoadSignerBinaryPath retrieves the path of the signer binary from the config file.
export function load_signer_binary_path(config_file_path: string) -> (string, Error) {
    let mutable err: Error = nil
    _ = err
    let (json_file, _tmp) = os::open(config_file_path)
    err = _tmp
    if err != nil {
        if errors::is(err, os::err_not_exist) {
            return ("", err_config_unavailable)
        }
        return ("", err)
    }
    let (byte_value, _tmp_1) = io::read_all(json_file)
    err = _tmp_1
    if err != nil {
        return ("", err)
    }
    let config: EnterpriseCertificateConfig = EnterpriseCertificateConfig {}
    err = json::unmarshal(byte_value, &config)
    if err != nil {
        return ("", err)
    }
    let mutable signer_binary_path = config.libs.ecp
    if signer_binary_path == "" {
        return ("", err_config_unavailable)
    }
    signer_binary_path = strings::replace_all(signer_binary_path, "~", guess_home_dir())
    signer_binary_path = strings::replace_all(signer_binary_path, "$HOME", guess_home_dir())
    return (signer_binary_path, nil)
}

function guess_home_dir() -> string {
    {
        let v = os::getenv("HOME")
        if v != "" {
            return v
        }
    }
    {
        let (u, err) = user::current()
        if err == nil {
            return u.home_dir
        }
    }
    return ""
}

function get_default_config_file_directory() -> string {
    if runtime::GOOS == "windows" {
        return filepath::join(os::getenv("APPDATA"), "gcloud")
    }
    return filepath::join(guess_home_dir(), ".config/gcloud")
}

// GetDefaultConfigFilePath returns the default path of the enterprise certificate config file created by gCloud.
export function get_default_config_file_path() -> string {
    return filepath::join(get_default_config_file_directory(), CONFIG_FILE_NAME)
}

// GetConfigFilePathFromEnv returns the path associated with environment variable GOOGLE_API_CERTIFICATE_CONFIG
export function get_config_file_path_from_env() -> string {
    return os::getenv("GOOGLE_API_CERTIFICATE_CONFIG")
}

// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module google

import bufio
import context
import encoding.json
import errors
import fmt
import io
import net.http
import os
import os.user
import path.filepath
import runtime
import strings
import time
import "golang.org/x/oauth2"

struct SdkCredentials {
    export data: [struct { export credential: struct { export client_id: string `json:"client_id" xml:"ClientID,xdefault"`, export client_secret: string `json:"client_secret" xml:"ClientSecret,xdefault"`, export access_token: string `json:"access_token" xml:"AccessToken,xdefault"`, export refresh_token: string `json:"refresh_token" xml:"RefreshToken,xdefault"`, export token_expiry: &time::Time `json:"token_expiry" xml:"TokenExpiry,xdefault"` } `json:"credential" xml:"Credential,xdefault"`, export key: struct { export account: string `json:"account" xml:"Account,xdefault"`, export scope: string `json:"scope" xml:"Scope,xdefault"` } `json:"key" xml:"Key,xdefault"` }] `json:"Data" xml:"Data,xdefault"`,
}

// An SDKConfig provides access to tokens from an account already
// authorized via the Google Cloud SDK.
export struct SDKConfig {
    conf: oauth2::Config,
    initial_token: &oauth2::Token,
}

// NewSDKConfig creates an SDKConfig for the given Google Cloud SDK
// account. If account is empty, the account currently active in
// Google Cloud SDK properties is used.
// Google Cloud SDK credentials must be created by running `gcloud auth`
// before using this function.
// The Google Cloud SDK is available at https://cloud.google.com/sdk/.
export function new_sdk_config(mutable account: string) -> (&SDKConfig, Error) {
    let (config_path, mutable err) = sdk_config_path()
    if err != nil {
        return (nil, fmt::errorf("oauth2/google: error getting SDK config path: %v", err))
    }
    let credentials_path = filepath::join(config_path, "credentials")
    let (f, _tmp) = os::open(credentials_path)
    err = _tmp
    if err != nil {
        return (nil, fmt::errorf("oauth2/google: failed to load SDK credentials: %v", err))
    }
    defer f.close()
    let c: SdkCredentials = SdkCredentials {}
    {
        let mutable err_1 = json::new_decoder(f).decode(&c)
        if err_1 != nil {
            return (nil, fmt::errorf("oauth2/google: failed to decode SDK credentials from %q: %v", credentials_path, err_1))
        }
    }
    if c.data.length() == 0 {
        return (nil, fmt::errorf("oauth2/google: no credentials found in %q, run `gcloud auth login` to create one", credentials_path))
    }
    if account == "" {
        let properties_path = filepath::join(config_path, "properties")
        let (f_1, mutable err_2) = os::open(properties_path)
        if err_2 != nil {
            return (nil, fmt::errorf("oauth2/google: failed to load SDK properties: %v", err_2))
        }
        defer f_1.close()
        let (ini, _tmp_1) = parse_ini(f_1)
        err_2 = _tmp_1
        if err_2 != nil {
            return (nil, fmt::errorf("oauth2/google: failed to parse SDK properties %q: %v", properties_path, err_2))
        }
        let (core, mutable ok) = ini["core"]
        if not ok {
            return (nil, fmt::errorf("oauth2/google: failed to find [core] section in %v", ini))
        }
        let (active, _tmp_2) = core["account"]
        ok = _tmp_2
        if not ok {
            return (nil, fmt::errorf("oauth2/google: failed to find %q attribute in %v", "account", core))
        }
        account = active
    }
    for d in c.data {
        if (account == "") or (d.key.account == account) {
            if (d.credential.access_token == "") and (d.credential.refresh_token == "") {
                return (nil, fmt::errorf("oauth2/google: no token available for account %q", account))
            }
            let mutable expiry: time::Time = time::Time {}
            if d.credential.token_expiry != nil {
                expiry = *d.credential.token_expiry
            }
            return (&SDKConfig { conf: oauth2::Config { client_id: d.credential.client_id, client_secret: d.credential.client_secret, scopes: strings::split(d.key.scope, " "), endpoint: endpoint, redirect_url: "oob" }, initial_token: &oauth2::Token { access_token: d.credential.access_token, refresh_token: d.credential.refresh_token, expiry: expiry } }, nil)
        }
    }
    return (nil, fmt::errorf("oauth2/google: no such credentials for account %q", account))
}

// Client returns an HTTP client using Google Cloud SDK credentials to
// authorize requests. The token will auto-refresh as necessary. The
// underlying http.RoundTripper will be obtained using the provided
// context. The returned client and its Transport should not be
// modified.
export function (c: &SDKConfig).client(ctx: context::Context) -> &http::Client {
    return &http::Client { transport: &oauth2::Transport { source: c.token_source(ctx) } }
}

// TokenSource returns an oauth2.TokenSource that retrieve tokens from
// Google Cloud SDK credentials using the provided context.
// It will returns the current access token stored in the credentials,
// and refresh it when it expires, but it won't update the credentials
// with the new access token.
export function (c: &SDKConfig).token_source(ctx: context::Context) -> oauth2::TokenSource {
    return c.conf.token_source(ctx, c.initial_token)
}

// Scopes are the OAuth 2.0 scopes the current account is authorized for.
export function (c: &SDKConfig).scopes() -> [string] {
    return c.conf.scopes
}

function parse_ini(ini: io::Reader) -> ({string: {string: string}}, Error) {
    let mutable result = ({string: {string: string}}) { "": ({string: string})::new() }
    let scanner = bufio::new_scanner(ini)
    let mutable current_section = ""
    while scanner.scan() {
        let line = strings::trim_space(scanner.text())
        if strings::has_prefix(line, ";") {
            continue
        }
        if strings::has_prefix(line, "[") and strings::has_suffix(line, "]") {
            current_section = strings::trim_space(line[1..<line.length() - 1])
            result[current_section] = ({string: string})::new()
            continue
        }
        let parts = strings::split_n(line, "=", 2)
        if (parts.length() == 2) and (parts[0] != "") {
            result[current_section][strings::trim_space(parts[0])] = strings::trim_space(parts[1])
        }
    }
    {
        let err = scanner.err()
        if err != nil {
            return (nil, fmt::errorf("error scanning ini: %v", err))
        }
    }
    return (result, nil)
}

// sdkConfigPath tries to guess where the gcloud config is located.
// It can be overridden during tests.
let sdk_config_path = function() -> (string, Error) {
    if runtime::GOOS == "windows" {
        return (filepath::join(os::getenv("APPDATA"), "gcloud"), nil)
    }
    let home_dir = guess_unix_home_dir()
    if home_dir == "" {
        return ("", errors::new("unable to get current user home directory: os/user lookup failed; $HOME is empty"))
    }
    return (filepath::join(home_dir, ".config", "gcloud"), nil)
}

function guess_unix_home_dir() -> string {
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

/*
 *
 * Copyright 2021 Google LLC
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     https://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

// Package tokenmanager provides tokens for authenticating to S2A.

module tokenmanager

import fmt
import os
import "github.com/google/s2a-go/internal/proto/common_go_proto" as commonpb

const S2A_ACCESS_TOKEN_ENVIRONMENT_VARIABLE = "S2A_ACCESS_TOKEN"

// AccessTokenManager manages tokens for authenticating to S2A.
export interface AccessTokenManager {
    function default_token() -> (string, Error)
    function token(identity: &commonpb::Identity) -> (string, Error)
}

struct SingleTokenAccessTokenManager {
    token_field: string,
}

// NewSingleTokenAccessTokenManager returns a new AccessTokenManager instance
// that will always manage the same token.
//
// The token to be managed is read from the s2aAccessTokenEnvironmentVariable
// environment variable. If this environment variable is not set, then this
// function returns an error.
export function new_single_token_access_token_manager() -> (AccessTokenManager, Error) {
    let (token, variable_exists) = os::lookup_env(S2A_ACCESS_TOKEN_ENVIRONMENT_VARIABLE)
    if not variable_exists {
        return (nil, fmt::errorf("%s environment variable is not set", S2A_ACCESS_TOKEN_ENVIRONMENT_VARIABLE))
    }
    return (&SingleTokenAccessTokenManager { token_field: token }, nil)
}

// DefaultToken always returns the token managed by the
// singleTokenAccessTokenManager.
export function (m: &SingleTokenAccessTokenManager).default_token() -> (string, Error) {
    return (m.token_field, nil)
}

// Token always returns the token managed by the singleTokenAccessTokenManager.
export function (m: &SingleTokenAccessTokenManager).token(_: &commonpb::Identity) -> (string, Error) {
    return (m.token_field, nil)
}

// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module oauth2

import crypto.rand
import crypto.sha256
import encoding.base64
import net.url

const CODE_CHALLENGE_KEY = "code_challenge"
const CODE_CHALLENGE_METHOD_KEY = "code_challenge_method"
const CODE_VERIFIER_KEY = "code_verifier"

// GenerateVerifier generates a PKCE code verifier with 32 octets of randomness.
// This follows recommendations in RFC 7636.
//
// A fresh verifier should be generated for each authorization.
// The resulting verifier should be passed to [Config.AuthCodeURL] or [Config.DeviceAuth]
// with [S256ChallengeOption], and to [Config.Exchange] or [Config.DeviceAccessToken]
// with [VerifierOption].
export function generate_verifier() -> string {
    let data = ([byte])::with_length(32)
    {
        let (_, err) = rand::read(data)
        if err != nil {
            panic(err)
        }
    }
    return base64::raw_url_encoding.encode_to_string(data)
}

// VerifierOption returns a PKCE code verifier [AuthCodeOption]. It should only be
// passed to [Config.Exchange] or [Config.DeviceAccessToken].
export function verifier_option(verifier: string) -> AuthCodeOption {
    return SetParam { k: CODE_VERIFIER_KEY, v: verifier }
}

// S256ChallengeFromVerifier returns a PKCE code challenge derived from verifier with method S256.
//
// Prefer to use [S256ChallengeOption] where possible.
export function s256_challenge_from_verifier(verifier: string) -> string {
    let sha = sha256::sum256((verifier as [byte]))
    return base64::raw_url_encoding.encode_to_string(sha[..])
}

// S256ChallengeOption derives a PKCE code challenge from the verifier with
// method S256. It should be passed to [Config.AuthCodeURL] or [Config.DeviceAuth]
// only.
export function s256_challenge_option(verifier: string) -> AuthCodeOption {
    return ChallengeOption { challenge_method: "S256", challenge: s256_challenge_from_verifier(verifier) }
}

struct ChallengeOption {
    challenge_method: string,
    challenge: string,
}

function (p: ChallengeOption).set_value(m: url::Values) {
    m.set(CODE_CHALLENGE_METHOD_KEY, p.challenge_method)
    m.set(CODE_CHALLENGE_KEY, p.challenge)
}

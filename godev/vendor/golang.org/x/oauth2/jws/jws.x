// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package jws provides a partial implementation
// of JSON Web Signature encoding and decoding.
// It exists to support the [golang.org/x/oauth2] package.
//
// See RFC 7515.
//
// Deprecated: this package is not intended for public use and might be
// removed in the future. It exists for internal use only.
// Please switch to another JWS package or copy this package into your own
// source tree.

module jws

import bytes
import crypto
import crypto.rand
import crypto.rsa
import crypto.sha256
import encoding.base64
import encoding.json
import errors
import fmt
import strings
import time

// ClaimSet contains information about the JWT signature including the
// permissions being requested (scopes), the target of the token, the issuer,
// the time the token was issued, and the lifetime of the token.
export struct ClaimSet {
    export iss: string `json:"iss" xml:"Iss,xdefault"`,
    export scope: string `json:"scope,omitempty" xml:"Scope,xdefault"`,
    export aud: string `json:"aud" xml:"Aud,xdefault"`,
    export exp: int64 `json:"exp" xml:"Exp,xdefault"`,
    export iat: int64 `json:"iat" xml:"Iat,xdefault"`,
    export typ: string `json:"typ,omitempty" xml:"Typ,xdefault"`,
    export sub: string `json:"sub,omitempty" xml:"Sub,xdefault"`,
    export prn: string `json:"prn,omitempty" xml:"Prn,xdefault"`,
    export private_claims: {string: any} `json:"-" xml:"PrivateClaims,xdefault"`,
}

function (mutable c: &ClaimSet).encode() -> (string, Error) {
    let now = time::now().add(-10 * time::SECOND)
    if c.iat == 0 {
        c.iat = now.unix()
    }
    if c.exp == 0 {
        c.exp = now.add(time::HOUR).unix()
    }
    if c.exp < c.iat {
        return ("", fmt::errorf("jws: invalid Exp = %v; must be later than Iat = %v", c.exp, c.iat))
    }
    let (mutable b, mutable err) = json::marshal(c)
    if err != nil {
        return ("", err)
    }
    if c.private_claims.length() == 0 {
        return (base64::raw_url_encoding.encode_to_string(b), nil)
    }
    let (prv, _tmp) = json::marshal(c.private_claims)
    err = _tmp
    if err != nil {
        return ("", fmt::errorf("jws: invalid map of private claims %v", c.private_claims))
    }
    if not bytes::has_suffix(b, ([byte]) { '}' }) {
        return ("", fmt::errorf("jws: invalid JSON %s", b))
    }
    if not bytes::has_prefix(prv, ([byte]) { '{' }) {
        return ("", fmt::errorf("jws: invalid JSON %s", prv))
    }
    b[b.length() - 1] = ','
    b = b.extend(prv[1..])
    return (base64::raw_url_encoding.encode_to_string(b), nil)
}

// Header represents the header for the signed JWS payloads.
export struct Header {
    export algorithm: string `json:"alg" xml:"Algorithm,xdefault"`,
    export typ: string `json:"typ" xml:"Typ,xdefault"`,
    export key_id: string `json:"kid,omitempty" xml:"KeyID,xdefault"`,
}

function (h: &Header).encode() -> (string, Error) {
    let (b, err) = json::marshal(h)
    if err != nil {
        return ("", err)
    }
    return (base64::raw_url_encoding.encode_to_string(b), nil)
}

// Decode decodes a claim set from a JWS payload.
export function decode(payload: string) -> (&ClaimSet, Error) {
    let (_, claims, _, ok) = parse_token(payload)
    if not ok {
        return (nil, errors::new("jws: invalid token received"))
    }
    let (decoded, mutable err) = base64::raw_url_encoding.decode_string(claims)
    if err != nil {
        return (nil, err)
    }
    let c = &ClaimSet {}
    err = json::new_decoder(bytes::new_buffer(decoded)).decode(c)
    return (c, err)
}

// Signer returns a signature for the given data.
export type Signer = (data: [byte]) -> ([byte], Error)

// EncodeWithSigner encodes a header and claim set with the provided signer.
export function encode_with_signer(header: &Header, c: &ClaimSet, sg: Signer) -> (string, Error) {
    let (head, mutable err) = header.encode()
    if err != nil {
        return ("", err)
    }
    let (cs, _tmp) = c.encode()
    err = _tmp
    if err != nil {
        return ("", err)
    }
    let ss = fmt::sprintf("%s.%s", head, cs)
    let (sig, _tmp_1) = sg((ss as [byte]))
    err = _tmp_1
    if err != nil {
        return ("", err)
    }
    return (fmt::sprintf("%s.%s", ss, base64::raw_url_encoding.encode_to_string(sig)), nil)
}

// Encode encodes a signed JWS with provided header and claim set.
// This invokes [EncodeWithSigner] using [crypto/rsa.SignPKCS1v15] with the given RSA private key.
export function encode(header: &Header, c: &ClaimSet, key: &rsa::PrivateKey) -> (string, Error) {
    let sg = function(data: [byte]) -> ([byte], Error) {
        let h = sha256::new()
        h.write(data)
        return rsa::sign_pkcs1v15(rand::reader, key, crypto::SHA256, h.sum(nil))
    }
    return encode_with_signer(header, c, sg)
}

// Verify tests whether the provided JWT token's signature was produced by the private key
// associated with the supplied public key.
export function verify(token: string, key: &rsa::PublicKey) -> Error {
    let (header, claims, sig, ok) = parse_token(token)
    if not ok {
        return errors::new("jws: invalid token received, token must have 3 parts")
    }
    let (signature_string, err) = base64::raw_url_encoding.decode_string(sig)
    if err != nil {
        return err
    }
    let h = sha256::new()
    h.write(((header + TOKEN_DELIM + claims) as [byte]))
    return rsa::verify_pkcs1v15(key, crypto::SHA256, h.sum(nil), signature_string)
}

function parse_token(mutable s: string) -> (string, string, string, boolean) {
    let mutable header: string = ""
    _ = header
    let mutable claims: string = ""
    _ = claims
    let mutable sig: string = ""
    _ = sig
    let mutable ok: boolean = false
    _ = ok
    (header, s, ok) = strings::cut(s, TOKEN_DELIM)
    if not ok {
        return ("", "", "", false)
    }
    (claims, s, ok) = strings::cut(s, TOKEN_DELIM)
    if not ok {
        return ("", "", "", false)
    }
    (sig, _, ok) = strings::cut(s, TOKEN_DELIM)
    if ok {
        return ("", "", "", false)
    }
    return (header, claims, sig, true)
}

const TOKEN_DELIM = "."

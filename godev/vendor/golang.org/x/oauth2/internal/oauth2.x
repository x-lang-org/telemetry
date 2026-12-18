// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module internal

import crypto.rsa
import crypto.x509
import encoding.pem
import errors
import fmt

// ParseKey converts the binary contents of a private key file
// to an [*rsa.PrivateKey]. It detects whether the private key is in a
// PEM container or not. If so, it extracts the private key
// from PEM container before conversion. It only supports PEM
// containers with no passphrase.
export function parse_key(mutable key: [byte]) -> (&rsa::PrivateKey, Error) {
    let (block, _) = pem::decode(key)
    if block != nil {
        key = block.bytes
    }
    let (mutable parsed_key, mutable err) = x509::parse_pkcs8_private_key(key)
    if err != nil {
        (parsed_key, err) = x509::parse_pkcs1_private_key(key)
        if err != nil {
            return (nil, fmt::errorf("private key should be a PEM or plain PKCS1 or PKCS8; parse error: %v", err))
        }
    }
    let (parsed, ok) = try_as<&rsa::PrivateKey>(parsed_key)
    if not ok {
        return (nil, errors::new("private key is invalid"))
    }
    return (parsed, nil)
}

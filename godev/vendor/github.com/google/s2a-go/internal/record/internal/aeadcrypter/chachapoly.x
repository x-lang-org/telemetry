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

module aeadcrypter

import crypto.cipher
import fmt
import "golang.org/x/crypto/chacha20poly1305"

// Supported key size in bytes.
export const CHACHA20_POLY1305_KEY_SIZE = 32

// chachapoly is the struct that holds a CHACHA-POLY cipher for the S2A AEAD
// crypter.
struct Chachapoly {
    aead: cipher::AEAD,
}

// NewChachaPoly creates a Chacha-Poly crypter instance. Note that the key must
// be Chacha20Poly1305KeySize bytes in length.
export function new_chacha_poly(key: [byte]) -> (S2AAEADCrypter, Error) {
    if key.length() != CHACHA20_POLY1305_KEY_SIZE {
        return (nil, fmt::errorf("%d bytes, given: %d", CHACHA20_POLY1305_KEY_SIZE, key.length()))
    }
    let (c, err) = chacha20poly1305::new(key)
    if err != nil {
        return (nil, err)
    }
    return (&Chachapoly { aead: c }, nil)
}

// Encrypt is the encryption function. dst can contain bytes at the beginning of
// the ciphertext that will not be encrypted but will be authenticated. If dst
// has enough capacity to hold these bytes, the ciphertext and the tag, no
// allocation and copy operations will be performed. dst and plaintext may
// fully overlap or not at all.
export function (s: &Chachapoly).encrypt(dst: [byte], plaintext: [byte], nonce: [byte], aad: [byte]) -> ([byte], Error) {
    return encrypt(s.aead, dst, plaintext, nonce, aad)
}

export function (s: &Chachapoly).decrypt(dst: [byte], ciphertext: [byte], nonce: [byte], aad: [byte]) -> ([byte], Error) {
    return decrypt(s.aead, dst, ciphertext, nonce, aad)
}

export function (s: &Chachapoly).tag_size() -> integer {
    return TAG_SIZE
}

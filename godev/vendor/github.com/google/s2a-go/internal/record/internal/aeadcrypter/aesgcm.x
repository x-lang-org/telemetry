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

import crypto.aes
import crypto.cipher
import fmt

// Supported key sizes in bytes.
export const AES128_GCM_KEY_SIZE = 16
export const AES256_GCM_KEY_SIZE = 32

// aesgcm is the struct that holds an AES-GCM cipher for the S2A AEAD crypter.
struct Aesgcm {
    aead: cipher::AEAD,
}

// NewAESGCM creates an AES-GCM crypter instance. Note that the key must be
// either 128 bits or 256 bits.
export function new_aesgcm(key: [byte]) -> (S2AAEADCrypter, Error) {
    if (key.length() != AES128_GCM_KEY_SIZE) and (key.length() != AES256_GCM_KEY_SIZE) {
        return (nil, fmt::errorf("%d or %d bytes, given: %d", AES128_GCM_KEY_SIZE, AES256_GCM_KEY_SIZE, key.length()))
    }
    let (c, mutable err) = aes::new_cipher(key)
    if err != nil {
        return (nil, err)
    }
    let (a, _tmp) = cipher::new_gcm(c)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    return (&Aesgcm { aead: a }, nil)
}

// Encrypt is the encryption function. dst can contain bytes at the beginning of
// the ciphertext that will not be encrypted but will be authenticated. If dst
// has enough capacity to hold these bytes, the ciphertext and the tag, no
// allocation and copy operations will be performed. dst and plaintext may
// fully overlap or not at all.
export function (s: &Aesgcm).encrypt(dst: [byte], plaintext: [byte], nonce: [byte], aad: [byte]) -> ([byte], Error) {
    return encrypt(s.aead, dst, plaintext, nonce, aad)
}

export function (s: &Aesgcm).decrypt(dst: [byte], ciphertext: [byte], nonce: [byte], aad: [byte]) -> ([byte], Error) {
    return decrypt(s.aead, dst, ciphertext, nonce, aad)
}

export function (s: &Aesgcm).tag_size() -> integer {
    return TAG_SIZE
}

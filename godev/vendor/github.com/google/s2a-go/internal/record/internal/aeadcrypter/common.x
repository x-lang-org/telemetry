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

// TagSize is the tag size in bytes for AES-128-GCM-SHA256,
// AES-256-GCM-SHA384, and CHACHA20-POLY1305-SHA256.
export const TAG_SIZE = 16
// NonceSize is the size of the nonce in number of bytes for
// AES-128-GCM-SHA256, AES-256-GCM-SHA384, and CHACHA20-POLY1305-SHA256.
export const NONCE_SIZE = 12
// SHA256DigestSize is the digest size of sha256 in bytes.
export const SHA256_DIGEST_SIZE = 32
// SHA384DigestSize is the digest size of sha384 in bytes.
export const SHA384_DIGEST_SIZE = 48

// sliceForAppend takes a slice and a requested number of bytes. It returns a
// slice with the contents of the given slice followed by that many bytes and a
// second slice that aliases into it and contains only the extra bytes. If the
// original slice has sufficient capacity then no allocation is performed.
function slice_for_append(in: [byte], n: integer) -> ([byte], [byte]) {
    let mutable head: [byte] = nil
    _ = head
    let mutable tail: [byte] = nil
    _ = tail
    {
        let total = in.length() + n
        if in.capacity() >= total {
            head = in[..<total]
        } else {
            head = ([byte])::with_length(total)
            head.copy_from(in)
        }
    }
    tail = head[in.length()..]
    return (head, tail)
}

// encrypt is the encryption function for an AEAD crypter. aead determines
// the type of AEAD crypter. dst can contain bytes at the beginning of the
// ciphertext that will not be encrypted but will be authenticated. If dst has
// enough capacity to hold these bytes, the ciphertext and the tag, no
// allocation and copy operations will be performed. dst and plaintext may
// fully overlap or not at all.
function encrypt(aead: cipher::AEAD, mutable dst: [byte], plaintext: [byte], nonce: [byte], aad: [byte]) -> ([byte], Error) {
    if nonce.length() != NONCE_SIZE {
        return (nil, fmt::errorf("nonce size must be %d bytes. received: %d", NONCE_SIZE, nonce.length()))
    }
    let dlen = dst.length()
    let (_tmp, out) = slice_for_append(dst, plaintext.length() + TAG_SIZE)
    dst = _tmp
    let data = out[..<plaintext.length()]
    data.copy_from(plaintext)
    dst = aead.seal(dst[..<dlen], nonce, data, aad)
    return (dst, nil)
}

// decrypt is the decryption function for an AEAD crypter, where aead determines
// the type of AEAD crypter, and dst the destination bytes for the decrypted
// ciphertext. The dst buffer may fully overlap with plaintext or not at all.
function decrypt(aead: cipher::AEAD, dst: [byte], ciphertext: [byte], nonce: [byte], aad: [byte]) -> ([byte], Error) {
    if nonce.length() != NONCE_SIZE {
        return (nil, fmt::errorf("nonce size must be %d bytes. received: %d", NONCE_SIZE, nonce.length()))
    }
    let (plaintext, err) = aead.open(dst, nonce, ciphertext, aad)
    if err != nil {
        return (nil, fmt::errorf("message auth failed: %v", err))
    }
    return (plaintext, nil)
}

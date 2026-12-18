/*
 *
 * Copyright 2018 gRPC authors.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

module conn

import crypto.aes
import crypto.cipher
import "google.golang.org/grpc/credentials/alts/internal" as core

// Overflow length n in bytes, never encrypt more than 2^(n*8) frames (in
// each direction).
const OVERFLOW_LEN_AES128_GCM = 5

// aes128gcm is the struct that holds necessary information for ALTS record.
// The counter value is NOT included in the payload during the encryption and
// decryption operations.
struct Aes128gcm {
    in_counter: Counter,
    out_counter: Counter,
    aead: cipher::AEAD,
}

// NewAES128GCM creates an instance that uses aes128gcm for ALTS record.
export function new_aes128_gcm(side: core::Side, key: [byte]) -> (ALTSRecordCrypto, Error) {
    let (c, mutable err) = aes::new_cipher(key)
    if err != nil {
        return (nil, err)
    }
    let (a, _tmp) = cipher::new_gcm(c)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    return (&Aes128gcm { in_counter: new_in_counter(side, OVERFLOW_LEN_AES128_GCM), out_counter: new_out_counter(side, OVERFLOW_LEN_AES128_GCM), aead: a }, nil)
}

// Encrypt is the encryption function. dst can contain bytes at the beginning of
// the ciphertext that will not be encrypted but will be authenticated. If dst
// has enough capacity to hold these bytes, the ciphertext and the tag, no
// allocation and copy operations will be performed. dst and plaintext do not
// overlap.
export function (s: &Aes128gcm).encrypt(mutable dst: [byte], plaintext: [byte]) -> ([byte], Error) {
    let dlen = dst.length()
    let (_tmp, out) = slice_for_append(dst, plaintext.length() + GCM_TAG_SIZE)
    dst = _tmp
    let (seq, err) = s.out_counter.value()
    if err != nil {
        return (nil, err)
    }
    let data = out[..<plaintext.length()]
    data.copy_from(plaintext)
    dst = s.aead.seal(dst[..<dlen], seq, data, nil)
    s.out_counter.inc()
    return (dst, nil)
}

export function (s: &Aes128gcm).encryption_overhead() -> integer {
    return GCM_TAG_SIZE
}

export function (s: &Aes128gcm).decrypt(dst: [byte], ciphertext: [byte]) -> ([byte], Error) {
    let (seq, mutable err) = s.in_counter.value()
    if err != nil {
        return (nil, err)
    }
    let (plaintext, _tmp) = s.aead.open(dst, seq, ciphertext, nil)
    err = _tmp
    if err != nil {
        return (nil, err_auth)
    }
    s.in_counter.inc()
    return (plaintext, nil)
}

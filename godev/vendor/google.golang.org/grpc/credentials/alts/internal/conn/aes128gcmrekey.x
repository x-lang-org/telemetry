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

import crypto.cipher
import "google.golang.org/grpc/credentials/alts/internal" as core

// Overflow length n in bytes, never encrypt more than 2^(n*8) frames (in
// each direction).
const OVERFLOW_LEN_AES128_GCM_REKEY = 8
const NONCE_LEN = 12
const AEAD_KEY_LEN = 16
const KDF_KEY_LEN = 32
const KDF_COUNTER_OFFSET = 2
const KDF_COUNTER_LEN = 6
const SIZE_UINT64 = 8

// aes128gcmRekey is the struct that holds necessary information for ALTS record.
// The counter value is NOT included in the payload during the encryption and
// decryption operations.
struct Aes128gcmRekey {
    in_counter: Counter,
    out_counter: Counter,
    in_aead: cipher::AEAD,
    out_aead: cipher::AEAD,
}

// NewAES128GCMRekey creates an instance that uses aes128gcm with rekeying
// for ALTS record. The key argument should be 44 bytes, the first 32 bytes
// are used as a key for HKDF-expand and the remaining 12 bytes are used
// as a random mask for the counter.
export function new_aes128_gcm_rekey(side: core::Side, key: [byte]) -> (ALTSRecordCrypto, Error) {
    let in_counter = new_in_counter(side, OVERFLOW_LEN_AES128_GCM_REKEY)
    let out_counter = new_out_counter(side, OVERFLOW_LEN_AES128_GCM_REKEY)
    let (in_aead, mutable err) = new_rekey_aead(key)
    if err != nil {
        return (nil, err)
    }
    let (out_aead, _tmp) = new_rekey_aead(key)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    return (&Aes128gcmRekey { in_counter: in_counter, out_counter: out_counter, in_aead: in_aead, out_aead: out_aead }, nil)
}

// Encrypt is the encryption function. dst can contain bytes at the beginning of
// the ciphertext that will not be encrypted but will be authenticated. If dst
// has enough capacity to hold these bytes, the ciphertext and the tag, no
// allocation and copy operations will be performed. dst and plaintext do not
// overlap.
export function (s: &Aes128gcmRekey).encrypt(mutable dst: [byte], plaintext: [byte]) -> ([byte], Error) {
    let dlen = dst.length()
    let (_tmp, out) = slice_for_append(dst, plaintext.length() + GCM_TAG_SIZE)
    dst = _tmp
    let (seq, err) = s.out_counter.value()
    if err != nil {
        return (nil, err)
    }
    let data = out[..<plaintext.length()]
    data.copy_from(plaintext)
    dst = s.out_aead.seal(dst[..<dlen], seq, data, nil)
    s.out_counter.inc()
    return (dst, nil)
}

export function (s: &Aes128gcmRekey).encryption_overhead() -> integer {
    return GCM_TAG_SIZE
}

export function (s: &Aes128gcmRekey).decrypt(dst: [byte], ciphertext: [byte]) -> ([byte], Error) {
    let (seq, mutable err) = s.in_counter.value()
    if err != nil {
        return (nil, err)
    }
    let (plaintext, _tmp) = s.in_aead.open(dst, seq, ciphertext, nil)
    err = _tmp
    if err != nil {
        return (nil, err_auth)
    }
    s.in_counter.inc()
    return (plaintext, nil)
}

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

import bytes
import crypto.aes
import crypto.cipher
import crypto.hmac
import crypto.sha256
import encoding.binary
import fmt
import strconv

// rekeyAEAD holds the necessary information for an AEAD based on
// AES-GCM that performs nonce-based key derivation and XORs the
// nonce with a random mask.
struct RekeyAEAD {
    kdf_key: [byte],
    kdf_counter: [byte],
    nonce_mask: [byte],
    nonce_buf: [byte],
    gcm_aead: cipher::AEAD,
}

// KeySizeError signals that the given key does not have the correct size.
export type KeySizeError = integer

export function (k: KeySizeError).error() -> string {
    return "alts/conn: invalid key size " + strconv::itoa((k as integer))
}

// newRekeyAEAD creates a new instance of aes128gcm with rekeying.
// The key argument should be 44 bytes, the first 32 bytes are used as a key
// for HKDF-expand and the remaining 12 bytes are used as a random mask for
// the counter.
function new_rekey_aead(key: [byte]) -> (&RekeyAEAD, Error) {
    let k = key.length()
    if k != (KDF_KEY_LEN + NONCE_LEN) {
        return (nil, (k as KeySizeError))
    }
    return (&RekeyAEAD { kdf_key: key[..<KDF_KEY_LEN], kdf_counter: ([byte])::with_length(KDF_COUNTER_LEN), nonce_mask: key[KDF_KEY_LEN..], nonce_buf: ([byte])::with_length(NONCE_LEN), gcm_aead: nil }, nil)
}

// Seal rekeys if nonce[2:8] is different than in the last call, masks the nonce,
// and calls Seal for aes128gcm.
export function (s: &RekeyAEAD).seal(dst: [byte], nonce: [byte], plaintext: [byte], additional_data: [byte]) -> [byte] {
    {
        let err = s.rekey_if_required(nonce)
        if err != nil {
            panic(fmt::sprintf("Rekeying failed with: %s", err.error()))
        }
    }
    mask_nonce(s.nonce_buf, nonce, s.nonce_mask)
    return s.gcm_aead.seal(dst, s.nonce_buf, plaintext, additional_data)
}

// Open rekeys if nonce[2:8] is different than in the last call, masks the nonce,
// and calls Open for aes128gcm.
export function (s: &RekeyAEAD).open(dst: [byte], nonce: [byte], ciphertext: [byte], additional_data: [byte]) -> ([byte], Error) {
    {
        let err = s.rekey_if_required(nonce)
        if err != nil {
            return (nil, err)
        }
    }
    mask_nonce(s.nonce_buf, nonce, s.nonce_mask)
    return s.gcm_aead.open(dst, s.nonce_buf, ciphertext, additional_data)
}

// rekeyIfRequired creates a new aes128gcm AEAD if the existing AEAD is nil
// or cannot be used with given nonce.
function (mutable s: &RekeyAEAD).rekey_if_required(nonce: [byte]) -> Error {
    let new_kdf_counter = nonce[KDF_COUNTER_OFFSET..<KDF_COUNTER_OFFSET + KDF_COUNTER_LEN]
    if (s.gcm_aead != nil) and bytes::equal(new_kdf_counter, s.kdf_counter) {
        return nil
    }
    s.kdf_counter.copy_from(new_kdf_counter)
    let (a, mutable err) = aes::new_cipher(hkdf_expand(s.kdf_key, s.kdf_counter))
    if err != nil {
        return err
    }
    (s.gcm_aead, err) = cipher::new_gcm(a)
    return err
}

// maskNonce XORs the given nonce with the mask and stores the result in dst.
function mask_nonce(dst: [byte], nonce: [byte], mask: [byte]) {
    let nonce1 = binary::little_endian.uint64(nonce[..<SIZE_UINT64])
    let nonce2 = binary::little_endian.uint32(nonce[SIZE_UINT64..])
    let mask1 = binary::little_endian.uint64(mask[..<SIZE_UINT64])
    let mask2 = binary::little_endian.uint32(mask[SIZE_UINT64..])
    binary::little_endian.put_uint64(dst[..<SIZE_UINT64], nonce1 ^ mask1)
    binary::little_endian.put_uint32(dst[SIZE_UINT64..], nonce2 ^ mask2)
}

// NonceSize returns the required nonce size.
export function (s: &RekeyAEAD).nonce_size() -> integer {
    return s.gcm_aead.nonce_size()
}

// Overhead returns the ciphertext overhead.
export function (s: &RekeyAEAD).overhead() -> integer {
    return s.gcm_aead.overhead()
}

// hkdfExpand computes the first 16 bytes of the HKDF-expand function
// defined in RFC5869.
function hkdf_expand(key: [byte], info: [byte]) -> [byte] {
    let mac = hmac::new(sha256::new, key)
    mac.write(info)
    mac.write(([byte]) { 0x01 }[..])
    return mac.sum(nil)[..<AEAD_KEY_LEN]
}

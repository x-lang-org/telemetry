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

// Package halfconn manages the inbound or outbound traffic of a TLS 1.3
// connection.

module halfconn

import fmt
import sync
import "github.com/google/s2a-go/internal/proto/common_go_proto" as s2apb
import "github.com/google/s2a-go/internal/record/internal/aeadcrypter"
import "golang.org/x/crypto/cryptobyte"

// The constants below were taken from Section 7.2 and 7.3 in
// https://tools.ietf.org/html/rfc8446#section-7. They are used as the label
// in HKDF-Expand-Label.
const TLS13_KEY = "tls13 key"
const TLS13_NONCE = "tls13 iv"
const TLS13_UPDATE = "tls13 traffic upd"

// S2AHalfConnection stores the state of the TLS 1.3 connection in the
// inbound or outbound direction.
export struct S2AHalfConnection {
    cs: Ciphersuite,
    expander: HkdfExpander,
    mutex: sync::Mutex,
    aead_crypter: aeadcrypter::S2AAEADCrypter,
    sequence: Counter,
    traffic_secret: [byte],
    nonce: [byte],
}

// New creates a new instance of S2AHalfConnection given a ciphersuite and a
// traffic secret.
export function new(ciphersuite: s2apb::Ciphersuite, traffic_secret: [byte], sequence: uint64) -> (&S2AHalfConnection, Error) {
    let (cs, mutable err) = new_ciphersuite(ciphersuite)
    if err != nil {
        return (nil, fmt::errorf("failed to create new ciphersuite: %v", ciphersuite))
    }
    if cs.traffic_secret_size() != traffic_secret.length() {
        return (nil, fmt::errorf("supplied traffic secret must be %v bytes, given: %v bytes", cs.traffic_secret_size(), traffic_secret.length()))
    }
    let hc = &S2AHalfConnection { cs: cs, expander: new_default_hkdf_expander(cs.hash_function()), sequence: new_counter(sequence), traffic_secret: traffic_secret }
    {
        err = hc.update_crypter_and_nonce(hc.traffic_secret)
        if err != nil {
            return (nil, fmt::errorf("failed to create half connection using traffic secret: %v", err))
        }
    }
    return (hc, nil)
}

// Encrypt encrypts the plaintext and computes the tag of dst and plaintext.
// dst and plaintext may fully overlap or not at all. Note that the sequence
// number will still be incremented on failure, unless the sequence has
// overflowed.
export function (hc: &S2AHalfConnection).encrypt(dst: [byte], plaintext: [byte], aad: [byte]) -> ([byte], Error) {
    hc.mutex.lock()
    let (sequence, err) = hc.get_and_increment_sequence()
    if err != nil {
        hc.mutex.unlock()
        return (nil, err)
    }
    let nonce = hc.masked_nonce(sequence)
    let crypter = hc.aead_crypter
    hc.mutex.unlock()
    return crypter.encrypt(dst, plaintext, nonce, aad)
}

// Decrypt decrypts ciphertext and verifies the tag. dst and ciphertext may
// fully overlap or not at all. Note that the sequence number will still be
// incremented on failure, unless the sequence has overflowed.
export function (hc: &S2AHalfConnection).decrypt(dst: [byte], ciphertext: [byte], aad: [byte]) -> ([byte], Error) {
    hc.mutex.lock()
    let (sequence, err) = hc.get_and_increment_sequence()
    if err != nil {
        hc.mutex.unlock()
        return (nil, err)
    }
    let nonce = hc.masked_nonce(sequence)
    let crypter = hc.aead_crypter
    hc.mutex.unlock()
    return crypter.decrypt(dst, ciphertext, nonce, aad)
}

// UpdateKey advances the traffic secret key, as specified in
// https://tools.ietf.org/html/rfc8446#section-7.2. In addition, it derives
// a new key and nonce, and resets the sequence number.
export function (mutable hc: &S2AHalfConnection).update_key() -> Error {
    hc.mutex.lock()
    defer hc.mutex.unlock()
    let mutable err: Error = nil
    (hc.traffic_secret, err) = hc.derive_secret(hc.traffic_secret, (TLS13_UPDATE as [byte]), hc.cs.traffic_secret_size())
    if err != nil {
        return fmt::errorf("failed to derive traffic secret: %v", err)
    }
    {
        err = hc.update_crypter_and_nonce(hc.traffic_secret)
        if err != nil {
            return fmt::errorf("failed to update half connection: %v", err)
        }
    }
    hc.sequence.reset()
    return nil
}

// TagSize returns the tag size in bytes of the underlying AEAD crypter.
export function (hc: &S2AHalfConnection).tag_size() -> integer {
    return hc.aead_crypter.tag_size()
}

// updateCrypterAndNonce takes a new traffic secret and updates the crypter
// and nonce. Note that the mutex must be held while calling this function.
function (mutable hc: &S2AHalfConnection).update_crypter_and_nonce(new_traffic_secret: [byte]) -> Error {
    let (key, mutable err) = hc.derive_secret(new_traffic_secret, (TLS13_KEY as [byte]), hc.cs.key_size())
    if err != nil {
        return fmt::errorf("failed to update key: %v", err)
    }
    (hc.nonce, err) = hc.derive_secret(new_traffic_secret, (TLS13_NONCE as [byte]), hc.cs.nonce_size())
    if err != nil {
        return fmt::errorf("failed to update nonce: %v", err)
    }
    (hc.aead_crypter, err) = hc.cs.aead_crypter(key)
    if err != nil {
        return fmt::errorf("failed to update AEAD crypter: %v", err)
    }
    return nil
}

// getAndIncrement returns the current sequence number and increments it. Note
// that the mutex must be held while calling this function.
function (hc: &S2AHalfConnection).get_and_increment_sequence() -> (uint64, Error) {
    let (sequence, err) = hc.sequence.value()
    if err != nil {
        return (0, err)
    }
    hc.sequence.increment()
    return (sequence, nil)
}

// maskedNonce creates a copy of the nonce that is masked with the sequence
// number. Note that the mutex must be held while calling this function.
function (hc: &S2AHalfConnection).masked_nonce(sequence: uint64) -> [byte] {
    const UINT64_SIZE = 8
    let mutable nonce = ([byte])::with_length(hc.nonce.length())
    nonce.copy_from(hc.nonce)
    {
        let mutable i = 0
        while i < UINT64_SIZE {
            nonce[(aeadcrypter::NONCE_SIZE - UINT64_SIZE) + i] ^= ((sequence >> ((56 - (UINT64_SIZE * i)) as uint64)) as byte)
            i += 1
        }
    }
    return nonce
}

// deriveSecret implements the Derive-Secret function, as specified in
// https://tools.ietf.org/html/rfc8446#section-7.1.
function (hc: &S2AHalfConnection).derive_secret(secret: [byte], label_: [byte], length: integer) -> ([byte], Error) {
    let hkdf_label: cryptobyte::Builder = cryptobyte::Builder {}
    hkdf_label.add_uint16((length as uint16))
    hkdf_label.add_uint8_length_prefixed(function(b: &cryptobyte::Builder) {
        b.add_bytes(label_)
    })
    hkdf_label.add_uint8_length_prefixed(function(b_1: &cryptobyte::Builder) {
        b_1.add_bytes(("" as [byte]))
    })
    let (hkdf_label_bytes, err) = hkdf_label.bytes()
    if err != nil {
        return (nil, fmt::errorf("deriveSecret failed: %v", err))
    }
    return hc.expander.expand(secret, hkdf_label_bytes, length)
}

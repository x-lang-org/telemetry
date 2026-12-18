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

module halfconn

import crypto.sha256
import crypto.sha512
import fmt
import hash
import "github.com/google/s2a-go/internal/proto/common_go_proto" as s2apb
import "github.com/google/s2a-go/internal/record/internal/aeadcrypter"

// ciphersuite is the interface for retrieving ciphersuite-specific information
// and utilities.
interface Ciphersuite {
    private function key_size() -> integer
    private function nonce_size() -> integer
    private function traffic_secret_size() -> integer
    private function hash_function() -> () -> hash::Hash
    private function aead_crypter(key: [byte]) -> (aeadcrypter::S2AAEADCrypter, Error)
}

function new_ciphersuite(ciphersuite: s2apb::Ciphersuite) -> (Ciphersuite, Error) {
    when ciphersuite is {
        s2apb::CIPHERSUITE_AES128_GCM_SHA256 => {
            return (&Aesgcm128sha256 {}, nil)
        }
        s2apb::CIPHERSUITE_AES256_GCM_SHA384 => {
            return (&Aesgcm256sha384 {}, nil)
        }
        s2apb::CIPHERSUITE_CHACHA20_POLY1305_SHA256 => {
            return (&Chachapolysha256 {}, nil)
        }
        _ => {
            return (nil, fmt::errorf("unrecognized ciphersuite: %v", ciphersuite))
        }
    }
}

// aesgcm128sha256 is the AES-128-GCM-SHA256 implementation of the ciphersuite
// interface.
struct Aesgcm128sha256 {
}

function (self_recv: Aesgcm128sha256).key_size() -> integer {
    return aeadcrypter::AES128_GCM_KEY_SIZE
}

function (self_recv: Aesgcm128sha256).nonce_size() -> integer {
    return aeadcrypter::NONCE_SIZE
}

function (self_recv: Aesgcm128sha256).traffic_secret_size() -> integer {
    return aeadcrypter::SHA256_DIGEST_SIZE
}

function (self_recv: Aesgcm128sha256).hash_function() -> () -> hash::Hash {
    return sha256::new
}

function (self_recv: Aesgcm128sha256).aead_crypter(key: [byte]) -> (aeadcrypter::S2AAEADCrypter, Error) {
    return aeadcrypter::new_aesgcm(key)
}

// aesgcm256sha384 is the AES-256-GCM-SHA384 implementation of the ciphersuite
// interface.
struct Aesgcm256sha384 {
}

function (self_recv: Aesgcm256sha384).key_size() -> integer {
    return aeadcrypter::AES256_GCM_KEY_SIZE
}

function (self_recv: Aesgcm256sha384).nonce_size() -> integer {
    return aeadcrypter::NONCE_SIZE
}

function (self_recv: Aesgcm256sha384).traffic_secret_size() -> integer {
    return aeadcrypter::SHA384_DIGEST_SIZE
}

function (self_recv: Aesgcm256sha384).hash_function() -> () -> hash::Hash {
    return sha512::new384
}

function (self_recv: Aesgcm256sha384).aead_crypter(key: [byte]) -> (aeadcrypter::S2AAEADCrypter, Error) {
    return aeadcrypter::new_aesgcm(key)
}

// chachapolysha256 is the ChaChaPoly-SHA256 implementation of the ciphersuite
// interface.
struct Chachapolysha256 {
}

function (self_recv: Chachapolysha256).key_size() -> integer {
    return aeadcrypter::CHACHA20_POLY1305_KEY_SIZE
}

function (self_recv: Chachapolysha256).nonce_size() -> integer {
    return aeadcrypter::NONCE_SIZE
}

function (self_recv: Chachapolysha256).traffic_secret_size() -> integer {
    return aeadcrypter::SHA256_DIGEST_SIZE
}

function (self_recv: Chachapolysha256).hash_function() -> () -> hash::Hash {
    return sha256::new
}

function (self_recv: Chachapolysha256).aead_crypter(key: [byte]) -> (aeadcrypter::S2AAEADCrypter, Error) {
    return aeadcrypter::new_chacha_poly(key)
}

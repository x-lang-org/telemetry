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

// Package aeadcrypter provides the interface for AEAD cipher implementations
// used by S2A's record protocol.

module aeadcrypter

// S2AAEADCrypter is the interface for an AEAD cipher used by the S2A record
// protocol.
export interface S2AAEADCrypter {
    function encrypt(dst: [byte], plaintext: [byte], nonce: [byte], aad: [byte]) -> ([byte], Error)
    function decrypt(dst: [byte], ciphertext: [byte], nonce: [byte], aad: [byte]) -> ([byte], Error)
    function tag_size() -> integer
}

/*
 *
 * Copyright 2020 gRPC authors.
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

// Package networktype declares the network type to be used in the default
// dialer. Attribute of a resolver.Address.

module networktype

import "google.golang.org/grpc/resolver"

// keyType is the key to use for storing State in Attributes.
type KeyType = string

const KEY = ("grpc.internal.transport.networktype" as KeyType)

// Set returns a copy of the provided address with attributes containing networkType.
export function set(mutable address: resolver::Address, network_type: string) -> resolver::Address {
    address.attributes = address.attributes.with_value(KEY, network_type)
    return address
}

// Get returns the network type in the resolver.Address and true, or "", false
// if not present.
export function get(address: resolver::Address) -> (string, boolean) {
    let v = address.attributes.value(KEY)
    if v == nil {
        return ("", false)
    }
    return (assert_as<string>(v), true)
}

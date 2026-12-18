/*
 *
 * Copyright 2024 gRPC authors.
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

// Package proxyattributes contains functions for getting and setting proxy
// attributes like the CONNECT address and user info.

module proxyattributes

import net.url
import "google.golang.org/grpc/resolver"

type KeyType = string

const PROXY_OPTIONS_KEY = ("grpc.resolver.delegatingresolver.proxyOptions" as KeyType)

// Options holds the proxy connection details needed during the CONNECT
// handshake.
export struct Options {
    export user: &url::Userinfo `json:"User" xml:"User,xdefault"`,
    export connect_addr: string `json:"ConnectAddr" xml:"ConnectAddr,xdefault"`,
}

// Set returns a copy of addr with opts set in its attributes.
export function set(mutable addr: resolver::Address, opts: Options) -> resolver::Address {
    addr.attributes = addr.attributes.with_value(PROXY_OPTIONS_KEY, opts)
    return addr
}

// Get returns the Options for the proxy [resolver.Address] and a boolean
// value representing if the attribute is present or not. The returned data
// should not be mutated.
export function get(addr: resolver::Address) -> (Options, boolean) {
    {
        let a = addr.attributes.value(PROXY_OPTIONS_KEY)
        if a != nil {
            return (assert_as<Options>(a), true)
        }
    }
    return (Options {}, false)
}

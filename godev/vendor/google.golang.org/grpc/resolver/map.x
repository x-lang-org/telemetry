/*
 *
 * Copyright 2021 gRPC authors.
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

module resolver

import encoding.base64
import iter
import sort
import strings

struct AddressMapEntry<T> {
    addr: Address,
    value: T,
}

// AddressMap is an AddressMapV2[any].  It will be deleted in an upcoming
// release of grpc-go.
//
// Deprecated: use the generic AddressMapV2 type instead.
export alias AddressMap = AddressMapV2<any>

// AddressMapV2 is a map of addresses to arbitrary values taking into account
// Attributes.  BalancerAttributes are ignored, as are Metadata and Type.
// Multiple accesses may not be performed concurrently.  Must be created via
// NewAddressMap; do not construct directly.
export struct AddressMapV2<T> {
    m: {Address: AddressMapEntryList<T>},
}

function to_map_key(addr: &Address) -> Address {
    return Address { addr: addr.addr, server_name: addr.server_name }
}

type AddressMapEntryList<T> = [&AddressMapEntry<T>]

// NewAddressMap creates a new AddressMapV2[any].
//
// Deprecated: use the generic NewAddressMapV2 constructor instead.
export function new_address_map() -> &AddressMap {
    return new_address_map_v2<any>()
}

// NewAddressMapV2 creates a new AddressMapV2.
export function new_address_map_v2<T>() -> &AddressMapV2<T> {
    return &AddressMapV2<T> { m: ({Address: AddressMapEntryList<T>})::new() }
}

// find returns the index of addr in the addressMapEntry slice, or -1 if not
// present.
function (l: AddressMapEntryList<T>).find(addr: Address) -> integer {
    for (i, entry) in l {
        if entry.addr.attributes.equal(addr.attributes) {
            return i
        }
    }
    return -1
}

// Get returns the value for the address in the map, if present.
export function (a: &AddressMapV2<T>).get(addr: Address) -> (T, boolean) {
    let mutable value: T = T::zero()
    _ = value
    let addr_key = to_map_key(&addr)
    let entry_list = a.m[addr_key]
    {
        let entry = entry_list.find(addr)
        if entry != -1 {
            return (entry_list[entry].value, true)
        }
    }
    return (value, false)
}

// Set updates or adds the value to the address in the map.
export function (mutable a: &AddressMapV2<T>).set(addr: Address, value: T) {
    let addr_key = to_map_key(&addr)
    let mutable entry_list = a.m[addr_key]
    {
        let entry = entry_list.find(addr)
        if entry != -1 {
            entry_list[entry].value = value
            return
        }
    }
    a.m[addr_key] = entry_list.appending(&AddressMapEntry<T> { addr: addr, value: value })
}

// Delete removes addr from the map.
export function (mutable a: &AddressMapV2<T>).delete(addr: Address) {
    let addr_key = to_map_key(&addr)
    let mutable entry_list = a.m[addr_key]
    let entry = entry_list.find(addr)
    if entry == -1 {
        return
    }
    if entry_list.length() == 1 {
        entry_list = nil
    } else {
        entry_list[entry..].copy_from(entry_list[entry + 1..])
        entry_list = entry_list[..<entry_list.length() - 1]
    }
    a.m[addr_key] = entry_list
}

// Len returns the number of entries in the map.
export function (a: &AddressMapV2<T>).len() -> integer {
    let mutable ret = 0
    for (_, entry_list) in a.m {
        ret += entry_list.length()
    }
    return ret
}

// Keys returns a slice of all current map keys.
// Deprecated: Use AddressMapV2.All() instead.
export function (a: &AddressMapV2<T>).keys() -> [Address] {
    let mutable ret = ([Address])::with_capacity(a.len())
    for (_, entry_list) in a.m {
        for entry in entry_list {
            ret = ret.appending(entry.addr)
        }
    }
    return ret
}

// Values returns a slice of all current map values.
// Deprecated: Use AddressMapV2.All() instead.
export function (a: &AddressMapV2<T>).values() -> [T] {
    let mutable ret = ([T])::with_capacity(a.len())
    for (_, entry_list) in a.m {
        for entry in entry_list {
            ret = ret.appending(entry.value)
        }
    }
    return ret
}

// All returns an iterator over all elements.
export function (a: &AddressMapV2<T>).all() -> iter::Seq2<Address, T> {
    return function(yield: (Address, T) -> boolean) {
        for (_, entry_list) in a.m {
            for entry in entry_list {
                if not yield(entry.addr, entry.value) {
                    return
                }
            }
        }
    }
}

type EndpointMapKey = string

// EndpointMap is a map of endpoints to arbitrary values keyed on only the
// unordered set of address strings within an endpoint. This map is not thread
// safe, thus it is unsafe to access concurrently. Must be created via
// NewEndpointMap; do not construct directly.
export struct EndpointMap<T> {
    endpoints: {EndpointMapKey: EndpointData<T>},
}

struct EndpointData<T> {
    decoded_key: Endpoint,
    value: T,
}

// NewEndpointMap creates a new EndpointMap.
export function new_endpoint_map<T>() -> &EndpointMap<T> {
    return &EndpointMap<T> { endpoints: ({EndpointMapKey: EndpointData<T>})::new() }
}

// encodeEndpoint returns a string that uniquely identifies the unordered set of
// addresses within an endpoint.
function encode_endpoint(e: Endpoint) -> EndpointMapKey {
    let mutable addrs = ([string])::with_capacity(e.addresses.length())
    for addr in e.addresses {
        addrs = addrs.appending(base64::std_encoding.encode_to_string((addr.addr as [byte])))
    }
    sort::strings(addrs)
    return (strings::join(addrs, " ") as EndpointMapKey)
}

// Get returns the value for the address in the map, if present.
export function (em: &EndpointMap<T>).get(e: Endpoint) -> (T, boolean) {
    let mutable value: T = T::zero()
    _ = value
    let (val, found) = em.endpoints[encode_endpoint(e)]
    if found {
        return (val.value, true)
    }
    return (value, false)
}

// Set updates or adds the value to the address in the map.
export function (mutable em: &EndpointMap<T>).set(e: Endpoint, value: T) {
    let en = encode_endpoint(e)
    em.endpoints[en] = EndpointData<T> { decoded_key: Endpoint { addresses: e.addresses }, value: value }
}

// Len returns the number of entries in the map.
export function (em: &EndpointMap<T>).len() -> integer {
    return em.endpoints.length()
}

// Keys returns a slice of all current map keys, as endpoints specifying the
// addresses present in the endpoint keys, in which uniqueness is determined by
// the unordered set of addresses. Thus, endpoint information returned is not
// the full endpoint data (drops duplicated addresses and attributes) but can be
// used for EndpointMap accesses.
// Deprecated: Use EndpointMap.All() instead.
export function (em: &EndpointMap<T>).keys() -> [Endpoint] {
    let mutable ret = ([Endpoint])::with_capacity(em.endpoints.length())
    for (_, en) in em.endpoints {
        ret = ret.appending(en.decoded_key)
    }
    return ret
}

// Values returns a slice of all current map values.
// Deprecated: Use EndpointMap.All() instead.
export function (em: &EndpointMap<T>).values() -> [T] {
    let mutable ret = ([T])::with_capacity(em.endpoints.length())
    for (_, val) in em.endpoints {
        ret = ret.appending(val.value)
    }
    return ret
}

// All returns an iterator over all elements.
// The map keys are endpoints specifying the addresses present in the endpoint
// map, in which uniqueness is determined by the unordered set of addresses.
// Thus, endpoint information returned is not the full endpoint data (drops
// duplicated addresses and attributes) but can be used for EndpointMap
// accesses.
export function (em: &EndpointMap<T>).all() -> iter::Seq2<Endpoint, T> {
    return function(yield: (Endpoint, T) -> boolean) {
        for (_, en) in em.endpoints {
            if not yield(en.decoded_key, en.value) {
                return
            }
        }
    }
}

// Delete removes the specified endpoint from the map.
export function (em: &EndpointMap<T>).delete(e: Endpoint) {
    let en = encode_endpoint(e)
    em.endpoints.remove(en)
}

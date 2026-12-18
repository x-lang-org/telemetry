/*
 *
 * Copyright 2014 gRPC authors.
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

// Package metadata define the structure of the metadata supported by gRPC library.
// Please refer to https://github.com/grpc/grpc/blob/master/doc/PROTOCOL-HTTP2.md
// for more information about custom-metadata.

module metadata

import context
import fmt
import sort
import strings
import "google.golang.org/grpc/internal"

function init() {
    internal::from_outgoing_context_raw = from_outgoing_context_raw
}

// DecodeKeyValue returns k, v, nil.
//
// Deprecated: use k and v directly instead.
export function decode_key_value(k: string, v: string) -> (string, string, Error) {
    return (k, v, nil)
}

// MD is a mapping from metadata keys to values. Users should use the following
// two convenience functions New and Pairs to generate MD.
export type MD = {string: [string]}

// New creates an MD from a given key-value map.
//
// Only the following ASCII characters are allowed in keys:
//   - digits: 0-9
//   - uppercase letters: A-Z (normalized to lower)
//   - lowercase letters: a-z
//   - special characters: -_.
//
// Uppercase letters are automatically converted to lowercase.
//
// Keys beginning with "grpc-" are reserved for grpc-internal use only and may
// result in errors if set in metadata.
export function new(m: {string: string}) -> MD {
    let mutable md = make(MD, m.length())
    for (k, val) in m {
        let key = strings::to_lower(k)
        md[key] = md[key].appending(val)
    }
    return md
}

// Pairs returns an MD formed by the mapping of key, value ...
// Pairs panics if len(kv) is odd.
//
// Only the following ASCII characters are allowed in keys:
//   - digits: 0-9
//   - uppercase letters: A-Z (normalized to lower)
//   - lowercase letters: a-z
//   - special characters: -_.
//
// Uppercase letters are automatically converted to lowercase.
//
// Keys beginning with "grpc-" are reserved for grpc-internal use only and may
// result in errors if set in metadata.
export function pairs(kv: [string]...) -> MD {
    if (kv.length() % 2) == 1 {
        panic(fmt::sprintf("metadata: Pairs got the odd number of input pairs for metadata: %d", kv.length()))
    }
    let mutable md = make(MD, kv.length() / 2)
    {
        let mutable i = 0
        while i < kv.length() {
            let key = strings::to_lower(kv[i])
            md[key] = md[key].appending(kv[i + 1])
            i += 2
        }
    }
    return md
}

// loggableMetadataKeys is the set of metadata keys whose values are known not
// to carry credentials or other sensitive data, and are therefore safe to print
// verbatim in String. Values for any key not in this set are redacted. Keys are
// in metadata's canonical lowercase form.
//
// The list is intentionally restricted to standardized gRPC and HTTP/2 protocol
// headers. Everything else, including all application-defined keys, is
// censored.
// Note that this list might change as we add/remove support for
// metadata types.
let loggable_metadata_keys = ({string: boolean}) { "content-type": true, "te": true, "user-agent": true, "grpc-encoding": true, "grpc-accept-encoding": true, "grpc-timeout": true, "grpc-status": true, "grpc-message-type": true, "grpc-previous-rpc-attempts": true, "grpc-retry-pushback-ms": true }

// String implements fmt.Stringer to allow metadata to be printed when stored in
// a context.
//
// To avoid accidentally leaking credentials or other sensitive data (for
// example via log(md), or by logging a value that happens to contain metadata),
// String reports only keys on an allowlist of standardized, non-sensitive
// protocol headers (see loggableMetadataKeys). Every other key is omitted
// entirely, along with its values, because a key name may itself be sensitive;
// only the number of omitted keys is reported, as "<N redacted>". This is a
// best-effort guard against accidents, not a security boundary: a caller that
// genuinely wants the full contents can still print map[string][]string(md)
// directly.
//
// Note that this only affects verbs that use the Stringer, such as %v and %s.
// The %#v verb prints the underlying map with all values and is not redacted.
// Users should not rely on the output of this method to be stable
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a later
// release.
export function (md: MD).string() -> string {
    let mutable keys = ([string])::with_capacity(md.length())
    for (k, _) in md {
        if loggable_metadata_keys[strings::to_lower(k)] {
            keys = keys.appending(k)
        }
    }
    sort::strings(keys)
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("map[")
    for (i, k_1) in keys {
        if i > 0 {
            sb.write_byte(' ')
        }
        fmt::fprintf(&sb, "%s:%v", k_1, md[k_1])
    }
    {
        let redacted = md.length() - keys.length()
        if redacted > 0 {
            if keys.length() > 0 {
                sb.write_byte(' ')
            }
            fmt::fprintf(&sb, "<%d redacted>", redacted)
        }
    }
    sb.write_byte(']')
    return sb.string()
}

// Len returns the number of items in md.
export function (md: MD).len() -> integer {
    return md.length()
}

// Copy returns a copy of md.
export function (md: MD).copy() -> MD {
    let mutable out = make(MD, md.length())
    for (k, v) in md {
        out[k] = copy_of(v)
    }
    return out
}

// Get obtains the values for a given key.
//
// k is converted to lowercase before searching in md.
export function (md: MD).get(mutable k: string) -> [string] {
    k = strings::to_lower(k)
    return md[k]
}

// Set sets the value of a given key with a slice of values.
//
// k is converted to lowercase before storing in md.
export function (mutable md: MD).set(mutable k: string, vals: [string]...) {
    if vals.length() == 0 {
        return
    }
    k = strings::to_lower(k)
    md[k] = vals
}

// Append adds the values to key k, not overwriting what was already stored at
// that key.
//
// k is converted to lowercase before storing in md.
export function (mutable md: MD).append(mutable k: string, vals: [string]...) {
    if vals.length() == 0 {
        return
    }
    k = strings::to_lower(k)
    md[k] = md[k].extend(vals)
}

// Delete removes the values for a given key k which is converted to lowercase
// before removing it from md.
export function (md: MD).delete(mutable k: string) {
    k = strings::to_lower(k)
    md.remove(k)
}

// Join joins any number of mds into a single MD.
//
// The order of values for each key is determined by the order in which the mds
// containing those values are presented to Join.
export function join(mds: [MD]...) -> MD {
    let mutable out = MD::new()
    for md in mds {
        for (k, v) in md {
            out[k] = out[k].extend(v)
        }
    }
    return out
}

struct MdIncomingKey {
}

struct MdOutgoingKey {
}

// NewIncomingContext creates a new context with incoming md attached. md must
// not be modified after calling this function.
export function new_incoming_context(ctx: context::Context, md: MD) -> context::Context {
    return context::with_value(ctx, MdIncomingKey {}, md)
}

// NewOutgoingContext creates a new context with outgoing md attached. If used
// in conjunction with AppendToOutgoingContext, NewOutgoingContext will
// overwrite any previously-appended metadata. md must not be modified after
// calling this function.
export function new_outgoing_context(ctx: context::Context, md: MD) -> context::Context {
    return context::with_value(ctx, MdOutgoingKey {}, RawMD { md: md })
}

// AppendToOutgoingContext returns a new context with the provided kv merged
// with any existing metadata in the context. Please refer to the documentation
// of Pairs for a description of kv.
export function append_to_outgoing_context(ctx: context::Context, kv: [string]...) -> context::Context {
    if (kv.length() % 2) == 1 {
        panic(fmt::sprintf("metadata: AppendToOutgoingContext got an odd number of input pairs for metadata: %d", kv.length()))
    }
    let (md, _) = try_as<RawMD>(ctx.value(MdOutgoingKey {}))
    let mutable added = ([[string]])::with_length(md.added.length() + 1)
    added.copy_from(md.added)
    let mutable kv_copy = ([string])::with_capacity(kv.length())
    {
        let mutable i = 0
        while i < kv.length() {
            kv_copy = kv_copy.appending_all([strings::to_lower(kv[i]), kv[i + 1]])
            i += 2
        }
    }
    added[added.length() - 1] = kv_copy
    return context::with_value(ctx, MdOutgoingKey {}, RawMD { md: md.md, added: added })
}

// FromIncomingContext returns the incoming metadata in ctx if it exists.
//
// All keys in the returned MD are lowercase.
export function from_incoming_context(ctx: context::Context) -> (MD, boolean) {
    let (md, ok) = try_as<MD>(ctx.value(MdIncomingKey {}))
    if not ok {
        return (nil, false)
    }
    let mutable out = make(MD, md.length())
    for (k, v) in md {
        let key = strings::to_lower(k)
        out[key] = copy_of(v)
    }
    return (out, true)
}

// ValueFromIncomingContext returns the metadata value corresponding to the metadata
// key from the incoming metadata if it exists. Keys are matched in a case insensitive
// manner.
export function value_from_incoming_context(ctx: context::Context, key: string) -> [string] {
    let (md, ok) = try_as<MD>(ctx.value(MdIncomingKey {}))
    if not ok {
        return nil
    }
    {
        let (v, ok_1) = md[key]
        if ok_1 {
            return copy_of(v)
        }
    }
    for (k, v_1) in md {
        if strings::equal_fold(k, key) {
            return copy_of(v_1)
        }
    }
    return nil
}

function copy_of(v: [string]) -> [string] {
    let vals = ([string])::with_length(v.length())
    vals.copy_from(v)
    return vals
}

// fromOutgoingContextRaw returns the un-merged, intermediary contents of rawMD.
//
// Remember to perform strings.ToLower on the keys, for both the returned MD (MD
// is a map, there's no guarantee it's created using our helper functions) and
// the extra kv pairs (AppendToOutgoingContext doesn't turn them into
// lowercase).
function from_outgoing_context_raw(ctx: context::Context) -> (MD, [[string]], boolean) {
    let (raw, ok) = try_as<RawMD>(ctx.value(MdOutgoingKey {}))
    if not ok {
        return (nil, nil, false)
    }
    return (raw.md, raw.added, true)
}

// FromOutgoingContext returns the outgoing metadata in ctx if it exists.
//
// All keys in the returned MD are lowercase.
export function from_outgoing_context(ctx: context::Context) -> (MD, boolean) {
    let (raw, ok) = try_as<RawMD>(ctx.value(MdOutgoingKey {}))
    if not ok {
        return (nil, false)
    }
    let mutable md_size = raw.md.length()
    for i in 0..<raw.added.length() {
        md_size += raw.added[i].length() / 2
    }
    let mutable out = make(MD, md_size)
    for (k, v) in raw.md {
        let key = strings::to_lower(k)
        out[key] = copy_of(v)
    }
    for added in raw.added {
        if (added.length() % 2) == 1 {
            panic(fmt::sprintf("metadata: FromOutgoingContext got an odd number of input pairs for metadata: %d", added.length()))
        }
        {
            let mutable i_1 = 0
            while i_1 < added.length() {
                let key_1 = strings::to_lower(added[i_1])
                out[key_1] = out[key_1].appending(added[i_1 + 1])
                i_1 += 2
            }
        }
    }
    return (out, ok)
}

// ValueFromOutgoingContext returns the metadata value corresponding to the
// metadata key from the outgoing metadata if it exists. Keys are matched in a
// case-insensitive manner.
//
// Unlike FromOutgoingContext, this does not copy the entire outgoing metadata.
export function value_from_outgoing_context(ctx: context::Context, mutable key: string) -> [string] {
    let (raw, ok) = try_as<RawMD>(ctx.value(MdOutgoingKey {}))
    if not ok {
        return nil
    }
    key = strings::to_lower(key)
    let mutable matched_md: [string] = nil
    {
        let (v, ok_1) = raw.md[key]
        if ok_1 {
            matched_md = v
        } else {
            for (k, v_1) in raw.md {
                if strings::equal_fold(k, key) {
                    matched_md = v_1
                    break
                }
            }
        }
    }
    let mutable vals: [string] = nil
    for added in raw.added {
        if (added.length() % 2) == 1 {
            panic(fmt::sprintf("metadata: ValueFromOutgoingContext got an odd number of input pairs for metadata: %d", added.length()))
        }
        {
            let mutable i = 0
            while i < added.length() {
                if (added[i] == key) or strings::equal_fold(added[i], key) {
                    if vals == nil {
                        vals = ([string])::with_capacity(matched_md.length() + 1)
                        vals = vals.extend(matched_md)
                    }
                    vals = vals.appending(added[i + 1])
                }
                i += 2
            }
        }
    }
    if (vals == nil) and (matched_md != nil) {
        return copy_of(matched_md)
    }
    return vals
}

struct RawMD {
    md: MD,
    added: [[string]],
}

// Copyright 2018 Google Inc.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module uuid

import bytes
import crypto.rand
import encoding.hex
import errors
import fmt
import io
import strings
import sync

// A UUID is a 128 bit (16 byte) Universal Unique IDentifier as defined in RFC
// 4122.
export type UUID = [byte; 16]

// A Version represents a UUID's version.
export type Version = byte

// A Variant represents a UUID's variant.
export type Variant = byte

// Constants returned by Variant.
export const INVALID = (0 as Variant)
export const RFC4122 = (1 as Variant)
export const RESERVED = (2 as Variant)
export const MICROSOFT = (3 as Variant)
export const FUTURE = (4 as Variant)

const RAND_POOL_SIZE = 16 * 16

let mutable rander = rand::reader
let mutable pool_enabled = false
let mutable pool_mu: sync::Mutex
let mutable pool_pos = RAND_POOL_SIZE
let mutable pool: [byte; RAND_POOL_SIZE]

struct InvalidLengthError {
    len: integer,
}

export function (err: InvalidLengthError).error() -> string {
    return fmt::sprintf("invalid UUID length: %d", err.len)
}

// IsInvalidLengthError is matcher function for custom error invalidLengthError
export function is_invalid_length_error(err: Error) -> boolean {
    let (_, ok) = try_as<InvalidLengthError>(err)
    return ok
}

// Parse decodes s into a UUID or returns an error if it cannot be parsed.  Both
// the standard UUID forms defined in RFC 4122
// (xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx and
// urn:uuid:xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx) are decoded.  In addition,
// Parse accepts non-standard strings such as the raw hex encoding
// xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx and 38 byte "Microsoft style" encodings,
// e.g.  {xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx}.  Only the middle 36 bytes are
// examined in the latter case.  Parse should not be used to validate strings as
// it parses non-standard encodings as indicated above.
export function parse(mutable s: string) -> (UUID, Error) {
    let mutable uuid: UUID = ([byte; 16])::zero()
    when s.length() is {
        36 => {
        }
        (36 + 9) => {
            if not strings::equal_fold(s[..<9], "urn:uuid:") {
                return (uuid, fmt::errorf("invalid urn prefix: %q", s[..<9]))
            }
            s = s[9..]
        }
        (36 + 2) => {
            s = s[1..]
        }
        32 => {
            let mutable ok: boolean = false
            for i in 0..<uuid.length() {
                (uuid[i], ok) = xtob(s[i * 2], s[(i * 2) + 1])
                if not ok {
                    return (uuid, errors::new("invalid UUID format"))
                }
            }
            return (uuid, nil)
        }
        _ => {
            return (uuid, InvalidLengthError { len: s.length() })
        }
    }
    if (s[8] != '-') or (s[13] != '-') or (s[18] != '-') or (s[23] != '-') {
        return (uuid, errors::new("invalid UUID format"))
    }
    for (i_1, x) in ([integer; 16]) { 0, 2, 4, 6, 9, 11, 14, 16, 19, 21, 24, 26, 28, 30, 32, 34 } {
        let (v, mutable ok_1) = xtob(s[x], s[x + 1])
        if not ok_1 {
            return (uuid, errors::new("invalid UUID format"))
        }
        uuid[i_1] = v
    }
    return (uuid, nil)
}

// ParseBytes is like Parse, except it parses a byte slice instead of a string.
export function parse_bytes(mutable b: [byte]) -> (UUID, Error) {
    let mutable uuid: UUID = ([byte; 16])::zero()
    when b.length() is {
        36 => {
        }
        (36 + 9) => {
            if not bytes::equal_fold(b[..<9], ("urn:uuid:" as [byte])) {
                return (uuid, fmt::errorf("invalid urn prefix: %q", b[..<9]))
            }
            b = b[9..]
        }
        (36 + 2) => {
            b = b[1..]
        }
        32 => {
            let mutable ok: boolean = false
            {
                let mutable i = 0
                while i < 32 {
                    (uuid[i / 2], ok) = xtob(b[i], b[i + 1])
                    if not ok {
                        return (uuid, errors::new("invalid UUID format"))
                    }
                    i += 2
                }
            }
            return (uuid, nil)
        }
        _ => {
            return (uuid, InvalidLengthError { len: b.length() })
        }
    }
    if (b[8] != '-') or (b[13] != '-') or (b[18] != '-') or (b[23] != '-') {
        return (uuid, errors::new("invalid UUID format"))
    }
    for (i_1, x) in ([integer; 16]) { 0, 2, 4, 6, 9, 11, 14, 16, 19, 21, 24, 26, 28, 30, 32, 34 } {
        let (v, mutable ok_1) = xtob(b[x], b[x + 1])
        if not ok_1 {
            return (uuid, errors::new("invalid UUID format"))
        }
        uuid[i_1] = v
    }
    return (uuid, nil)
}

// MustParse is like Parse but panics if the string cannot be parsed.
// It simplifies safe initialization of global variables holding compiled UUIDs.
export function must_parse(s: string) -> UUID {
    let (uuid, err) = parse(s)
    if err != nil {
        panic("uuid: Parse(" + s + "): " + err.error())
    }
    return uuid
}

// FromBytes creates a new UUID from a byte slice. Returns an error if the slice
// does not have a length of 16. The bytes are copied from the slice.
export function from_bytes(b: [byte]) -> (UUID, Error) {
    let mutable uuid: UUID = ([byte; 16])::zero()
    _ = uuid
    let mutable err: Error = nil
    _ = err
    err = uuid.unmarshal_binary(b)
    return (uuid, err)
}

// Must returns uuid if err is nil and panics otherwise.
export function must(uuid: UUID, err: Error) -> UUID {
    if err != nil {
        panic(err)
    }
    return uuid
}

// Validate returns an error if s is not a properly formatted UUID in one of the following formats:
//   xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
//   urn:uuid:xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
//   xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
//   {xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx}
// It returns an error if the format is invalid, otherwise nil.
export function validate(mutable s: string) -> Error {
    when s.length() is {
        36 => {
        }
        (36 + 9) => {
            if not strings::equal_fold(s[..<9], "urn:uuid:") {
                return fmt::errorf("invalid urn prefix: %q", s[..<9])
            }
            s = s[9..]
        }
        (36 + 2) => {
            if (s[0] != '{') or (s[s.length() - 1] != '}') {
                return fmt::errorf("invalid bracketed UUID format")
            }
            s = s[1..<s.length() - 1]
        }
        32 => {
            {
                let mutable i = 0
                while i < s.length() {
                    let (_, ok) = xtob(s[i], s[i + 1])
                    if not ok {
                        return errors::new("invalid UUID format")
                    }
                    i += 2
                }
            }
        }
        _ => {
            return InvalidLengthError { len: s.length() }
        }
    }
    if s.length() == 36 {
        if (s[8] != '-') or (s[13] != '-') or (s[18] != '-') or (s[23] != '-') {
            return errors::new("invalid UUID format")
        }
        for x in ([integer]) { 0, 2, 4, 6, 9, 11, 14, 16, 19, 21, 24, 26, 28, 30, 32, 34 } {
            {
                let (_, ok_1) = xtob(s[x], s[x + 1])
                if not ok_1 {
                    return errors::new("invalid UUID format")
                }
            }
        }
    }
    return nil
}

// String returns the string form of uuid, xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
// , or "" if uuid is invalid.
export function (uuid: UUID).string() -> string {
    let buf: [byte; 36] = ([byte; 36])::zero()
    encode_hex(buf[..], uuid)
    return (buf[..] as string)
}

// URN returns the RFC 2141 URN form of uuid,
// urn:uuid:xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx,  or "" if uuid is invalid.
export function (uuid: UUID).urn() -> string {
    let buf: [byte; 36 + 9] = ([byte; 36 + 9])::zero()
    buf[..].copy_from("urn:uuid:")
    encode_hex(buf[9..], uuid)
    return (buf[..] as string)
}

function encode_hex(mutable dst: [byte], uuid: UUID) {
    hex::encode(dst, uuid[..<4])
    dst[8] = '-'
    hex::encode(dst[9..<13], uuid[4..<6])
    dst[13] = '-'
    hex::encode(dst[14..<18], uuid[6..<8])
    dst[18] = '-'
    hex::encode(dst[19..<23], uuid[8..<10])
    dst[23] = '-'
    hex::encode(dst[24..], uuid[10..])
}

// Variant returns the variant encoded in uuid.
export function (uuid: UUID).variant() -> Variant {
    when {
        ((uuid[8] & 0xc0) == 0x80) => {
            return RFC4122
        }
        ((uuid[8] & 0xe0) == 0xc0) => {
            return MICROSOFT
        }
        ((uuid[8] & 0xe0) == 0xe0) => {
            return FUTURE
        }
        _ => {
            return RESERVED
        }
    }
}

// Version returns the version of uuid.
export function (uuid: UUID).version() -> Version {
    return ((uuid[6] >> 4) as Version)
}

export function (v: Version).string() -> string {
    if v > 15 {
        return fmt::sprintf("BAD_VERSION_%d", v)
    }
    return fmt::sprintf("VERSION_%d", v)
}

export function (v: Variant).string() -> string {
    when v is {
        RFC4122 => {
            return "RFC4122"
        }
        RESERVED => {
            return "Reserved"
        }
        MICROSOFT => {
            return "Microsoft"
        }
        FUTURE => {
            return "Future"
        }
        INVALID => {
            return "Invalid"
        }
    }
    return fmt::sprintf("BadVariant%d", (v as integer))
}

// SetRand sets the random number generator to r, which implements io.Reader.
// If r.Read returns an error when the package requests random data then
// a panic will be issued.
//
// Calling SetRand with nil sets the random number generator to the default
// generator.
export function set_rand(r: io::Reader) {
    if r == nil {
        rander = rand::reader
        return
    }
    rander = r
}

// EnableRandPool enables internal randomness pool used for Random
// (Version 4) UUID generation. The pool contains random bytes read from
// the random number generator on demand in batches. Enabling the pool
// may improve the UUID generation throughput significantly.
//
// Since the pool is stored on the Go heap, this feature may be a bad fit
// for security sensitive applications.
//
// Both EnableRandPool and DisableRandPool are not thread-safe and should
// only be called when there is no possibility that New or any other
// UUID Version 4 generation function will be called concurrently.
export function enable_rand_pool() {
    pool_enabled = true
}

// DisableRandPool disables the randomness pool if it was previously
// enabled with EnableRandPool.
//
// Both EnableRandPool and DisableRandPool are not thread-safe and should
// only be called when there is no possibility that New or any other
// UUID Version 4 generation function will be called concurrently.
export function disable_rand_pool() {
    pool_enabled = false
    defer pool_mu.unlock()
    pool_mu.lock()
    pool_pos = RAND_POOL_SIZE
}

// UUIDs is a slice of UUID types.
export type UUIDs = [UUID]

// Strings returns a string slice containing the string form of each UUID in uuids.
export function (uuids: UUIDs).strings() -> [string] {
    let mutable uuid_strs = ([string])::with_length(uuids.length())
    for (i, uuid) in uuids {
        uuid_strs[i] = uuid.string()
    }
    return uuid_strs
}

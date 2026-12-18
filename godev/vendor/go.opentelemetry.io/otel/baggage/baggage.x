// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module baggage

import errors
import fmt
import net.url
import strings
import unicode.utf8
import "go.opentelemetry.io/otel/internal/baggage"

const MAX_PARSE_ERRORS = 5
// W3C Baggage specification limits.
// https://www.w3.org/TR/baggage/#limits
const MAX_MEMBERS = 64
const MAX_BYTES_PER_BAGGAGE_STRING = 8192
const LIST_DELIMITER = ","
const KEY_VALUE_DELIMITER = "="
const PROPERTY_DELIMITER = ";"

let err_invalid_key = errors::new("invalid key")
let err_invalid_value = errors::new("invalid value")
let err_invalid_property = errors::new("invalid baggage list-member property")
let err_invalid_member = errors::new("invalid baggage list-member")
let err_member_number = errors::new("too many list-members in baggage-string")
let err_baggage_bytes = errors::new("baggage-string too large")

// Property is an additional metadata entry for a baggage list-member.
export struct Property {
    key_field: string,
    value_field: string,
    has_value: boolean,
}

// NewKeyProperty returns a new Property for key.
//
// The passed key must be valid, non-empty UTF-8 string.
// If key is invalid, an error will be returned.
// However, the specific Propagators that are used to transmit baggage entries across
// component boundaries may impose their own restrictions on Property key.
// For example, the W3C Baggage specification restricts the Property keys to strings that
// satisfy the token definition from RFC7230, Section 3.2.6.
// For maximum compatibility, alphanumeric value are strongly recommended to be used as Property key.
export function new_key_property(key: string) -> (Property, Error) {
    if not validate_baggage_name(key) {
        return (new_invalid_property(), fmt::errorf("%w: %q", err_invalid_key, key))
    }
    let p = Property { key_field: key }
    return (p, nil)
}

// NewKeyValueProperty returns a new Property for key with value.
//
// The passed key must be compliant with W3C Baggage specification.
// The passed value must be percent-encoded as defined in W3C Baggage specification.
//
// Notice: Consider using [NewKeyValuePropertyRaw] instead
// that does not require percent-encoding of the value.
export function new_key_value_property(key: string, value: string) -> (Property, Error) {
    if not validate_key(key) {
        return (new_invalid_property(), fmt::errorf("%w: %q", err_invalid_key, key))
    }
    if not validate_value(value) {
        return (new_invalid_property(), fmt::errorf("%w: %q", err_invalid_value, value))
    }
    let (decoded_value, err) = url::path_unescape(value)
    if err != nil {
        return (new_invalid_property(), fmt::errorf("%w: %q", err_invalid_value, value))
    }
    return new_key_value_property_raw(key, decoded_value)
}

// NewKeyValuePropertyRaw returns a new Property for key with value.
//
// The passed key must be valid, non-empty UTF-8 string.
// The passed value must be valid UTF-8 string.
// However, the specific Propagators that are used to transmit baggage entries across
// component boundaries may impose their own restrictions on Property key.
// For example, the W3C Baggage specification restricts the Property keys to strings that
// satisfy the token definition from RFC7230, Section 3.2.6.
// For maximum compatibility, alphanumeric value are strongly recommended to be used as Property key.
export function new_key_value_property_raw(key: string, value: string) -> (Property, Error) {
    if not validate_baggage_name(key) {
        return (new_invalid_property(), fmt::errorf("%w: %q", err_invalid_key, key))
    }
    if not validate_baggage_value(value) {
        return (new_invalid_property(), fmt::errorf("%w: %q", err_invalid_value, value))
    }
    let p = Property { key_field: key, value_field: value, has_value: true }
    return (p, nil)
}

function new_invalid_property() -> Property {
    return Property {}
}

// parseProperty attempts to decode a Property from the passed string. It
// returns an error if the input is invalid according to the W3C Baggage
// specification.
function parse_property(property: string) -> (Property, Error) {
    if property == "" {
        return (new_invalid_property(), nil)
    }
    let (p, ok) = parse_property_internal(property)
    if not ok {
        return (new_invalid_property(), fmt::errorf("%w: %q", err_invalid_property, property))
    }
    return (p, nil)
}

// validate ensures p conforms to the W3C Baggage specification, returning an
// error otherwise.
function (p: Property).validate() -> Error {
    let err_func = function(err: Error) -> Error {
        return fmt::errorf("invalid property: %w", err)
    }
    if not validate_baggage_name(p.key_field) {
        return err_func(fmt::errorf("%w: %q", err_invalid_key, p.key_field))
    }
    if not p.has_value and (p.value_field != "") {
        return err_func(errors::new("inconsistent value"))
    }
    if p.has_value and not validate_baggage_value(p.value_field) {
        return err_func(fmt::errorf("%w: %q", err_invalid_value, p.value_field))
    }
    return nil
}

// Key returns the Property key.
export function (p: Property).key() -> string {
    return p.key_field
}

// Value returns the Property value. Additionally, a boolean value is returned
// indicating if the returned value is the empty if the Property has a value
// that is empty or if the value is not set.
export function (p: Property).value() -> (string, boolean) {
    return (p.value_field, p.has_value)
}

// String encodes Property into a header string compliant with the W3C Baggage
// specification.
// It would return empty string if the key is invalid with the W3C Baggage
// specification. This could happen for a UTF-8 key, as it may contain
// invalid characters.
export function (p: Property).string() -> string {
    if not validate_key(p.key_field) {
        return ""
    }
    if p.has_value {
        return fmt::sprintf("%s%s%v", p.key_field, KEY_VALUE_DELIMITER, value_escape(p.value_field))
    }
    return p.key_field
}

type Properties = [Property]

function from_internal_properties(i_props: [baggage::Property]) -> Properties {
    if i_props.length() == 0 {
        return nil
    }
    let mutable props = make(Properties, i_props.length())
    for (i, p) in i_props {
        props[i] = Property { key_field: p.key, value_field: p.value, has_value: p.has_value }
    }
    return props
}

function (p: Properties).as_internal() -> [baggage::Property] {
    if p.length() == 0 {
        return nil
    }
    let mutable i_props = ([baggage::Property])::with_length(p.length())
    for (i, prop) in p {
        i_props[i] = baggage::Property { key: prop.key_field, value: prop.value_field, has_value: prop.has_value }
    }
    return i_props
}

export function (p: Properties).copy() -> Properties {
    if p.length() == 0 {
        return nil
    }
    let props = make(Properties, p.length())
    props.copy_from(p)
    return props
}

// validate ensures each Property in p conforms to the W3C Baggage
// specification, returning an error otherwise.
function (p: Properties).validate() -> Error {
    for prop in p {
        {
            let err = prop.validate()
            if err != nil {
                return err
            }
        }
    }
    return nil
}

// String encodes properties into a header string compliant with the W3C Baggage
// specification.
export function (p: Properties).string() -> string {
    let mutable props = ([string])::with_capacity(p.length())
    for prop in p {
        let s = prop.string()
        if s != "" {
            props = props.appending(s)
        }
    }
    return strings::join(props, PROPERTY_DELIMITER)
}

// Member is a list-member of a baggage-string as defined by the W3C Baggage
// specification.
export struct Member {
    key_field: string,
    value_field: string,
    properties_field: Properties,
    has_data: boolean,
}

// NewMember returns a new Member from the passed arguments.
//
// The passed key must be compliant with W3C Baggage specification.
// The passed value must be percent-encoded as defined in W3C Baggage specification.
//
// Notice: Consider using [NewMemberRaw] instead
// that does not require percent-encoding of the value.
export function new_member(key: string, value: string, props: [Property]...) -> (Member, Error) {
    if not validate_key(key) {
        return (new_invalid_member(), fmt::errorf("%w: %q", err_invalid_key, key))
    }
    if not validate_value(value) {
        return (new_invalid_member(), fmt::errorf("%w: %q", err_invalid_value, value))
    }
    let (decoded_value, err) = url::path_unescape(value)
    if err != nil {
        return (new_invalid_member(), fmt::errorf("%w: %q", err_invalid_value, value))
    }
    return new_member_raw(key, decoded_value, props...)
}

// NewMemberRaw returns a new Member from the passed arguments.
//
// The passed key must be valid, non-empty UTF-8 string.
// The passed value must be valid UTF-8 string.
// However, the specific Propagators that are used to transmit baggage entries across
// component boundaries may impose their own restrictions on baggage key.
// For example, the W3C Baggage specification restricts the baggage keys to strings that
// satisfy the token definition from RFC7230, Section 3.2.6.
// For maximum compatibility, alphanumeric value are strongly recommended to be used as baggage key.
export function new_member_raw(key: string, value: string, props: [Property]...) -> (Member, Error) {
    let m = Member { key_field: key, value_field: value, properties_field: (props as Properties).copy(), has_data: true }
    {
        let err = m.validate()
        if err != nil {
            return (new_invalid_member(), err)
        }
    }
    return (m, nil)
}

function new_invalid_member() -> Member {
    return Member {}
}

// parseMember attempts to decode a Member from the passed string. It returns
// an error if the input is invalid according to the W3C Baggage
// specification.
function parse_member(member: string) -> (Member, Error) {
    let mutable props: Properties = nil
    let (key_value, properties, mutable found) = strings::cut(member, PROPERTY_DELIMITER)
    if found {
        for p_str in strings::split_seq(properties, PROPERTY_DELIMITER) {
            let (p, err) = parse_property(p_str)
            if err != nil {
                return (new_invalid_member(), err)
            }
            props = props.appending(p)
        }
    }
    let (k, v, _tmp) = strings::cut(key_value, KEY_VALUE_DELIMITER)
    found = _tmp
    if not found {
        return (new_invalid_member(), fmt::errorf("%w: %q", err_invalid_member, member))
    }
    let key = strings::trim_space(k)
    if not validate_key(key) {
        return (new_invalid_member(), fmt::errorf("%w: %q", err_invalid_key, key))
    }
    let raw_val = strings::trim_space(v)
    if not validate_value(raw_val) {
        return (new_invalid_member(), fmt::errorf("%w: %q", err_invalid_value, v))
    }
    let (unescape_val, err_1) = url::path_unescape(raw_val)
    if err_1 != nil {
        return (new_invalid_member(), fmt::errorf("%w: %w", err_invalid_value, err_1))
    }
    let value = replace_invalid_utf8_sequences(raw_val.length(), unescape_val)
    return (Member { key_field: key, value_field: value, properties_field: props, has_data: true }, nil)
}

// replaceInvalidUTF8Sequences replaces invalid UTF-8 sequences with '�'.
function replace_invalid_utf8_sequences(c: integer, unescape_val: string) -> string {
    if utf8::valid_string(unescape_val) {
        return unescape_val
    }
    let b: strings::Builder = strings::Builder {}
    b.grow(c)
    {
        let mutable i = 0
        while i < unescape_val.length() {
            let (r, size) = utf8::decode_rune_in_string(unescape_val[i..])
            if (r == utf8::RUNE_ERROR) and (size == 1) {
                (_, _) = b.write_string("�")
            } else {
                (_, _) = b.write_rune(r)
            }
            i += size
        }
    }
    return b.string()
}

// validate ensures m conforms to the W3C Baggage specification.
// A key must be an ASCII string, returning an error otherwise.
function (m: Member).validate() -> Error {
    if not m.has_data {
        return fmt::errorf("%w: %q", err_invalid_member, m)
    }
    if not validate_baggage_name(m.key_field) {
        return fmt::errorf("%w: %q", err_invalid_key, m.key_field)
    }
    if not validate_baggage_value(m.value_field) {
        return fmt::errorf("%w: %q", err_invalid_value, m.value_field)
    }
    return m.properties_field.validate()
}

// Key returns the Member key.
export function (m: Member).key() -> string {
    return m.key_field
}

// Value returns the Member value.
export function (m: Member).value() -> string {
    return m.value_field
}

// Properties returns a copy of the Member properties.
export function (m: Member).properties() -> [Property] {
    return m.properties_field.copy()
}

// String encodes Member into a header string compliant with the W3C Baggage
// specification.
// It would return empty string if the key is invalid with the W3C Baggage
// specification. This could happen for a UTF-8 key, as it may contain
// invalid characters.
export function (m: Member).string() -> string {
    if not validate_key(m.key_field) {
        return ""
    }
    let mutable s = m.key_field + KEY_VALUE_DELIMITER + value_escape(m.value_field)
    if m.properties_field.length() > 0 {
        s += PROPERTY_DELIMITER + m.properties_field.string()
    }
    return s
}

// Baggage is a list of baggage members representing the baggage-string as
// defined by the W3C Baggage specification.
export struct Baggage {
    list: baggage::List,
}

// New returns a new valid Baggage. It returns an error if it results in a
// Baggage exceeding limits set in that specification.
//
// If the resulting Baggage exceeds the maximum allowed members or bytes,
// members are dropped until the limits are satisfied and an error is returned
// along with the partial result.
//
// It expects all the provided members to have already been validated.
export function new(members: [Member]...) -> (Baggage, Error) {
    if members.length() == 0 {
        return (Baggage {}, nil)
    }
    let mutable b = make(baggage::List)
    for m in members {
        if not m.has_data {
            return (Baggage {}, err_invalid_member)
        }
        b[m.key_field] = baggage::Item { value: m.value_field, properties: m.properties_field.as_internal() }
    }
    let mutable truncate_err: Error = nil
    if b.length() > MAX_MEMBERS {
        truncate_err = errors::join(truncate_err, err_member_number)
        for (k, _) in b {
            if b.length() <= MAX_MEMBERS {
                break
            }
            b.remove(k)
        }
    }
    let mutable total_bytes = 0
    let mutable first = true
    for (k_1, _) in b {
        let m_1 = Member { key_field: k_1, value_field: b[k_1].value, properties_field: from_internal_properties(b[k_1].properties) }
        let mutable member_size = m_1.string().length()
        if not first {
            member_size += 1
        }
        if (total_bytes + member_size) > MAX_BYTES_PER_BAGGAGE_STRING {
            truncate_err = errors::join(truncate_err, fmt::errorf("%w: %d", err_baggage_bytes, total_bytes + member_size))
            b.remove(k_1)
            continue
        }
        total_bytes += member_size
        first = false
    }
    return (Baggage { list: b }, truncate_err)
}

// Parse attempts to decode a baggage-string from the passed string. It
// returns an error if the input is invalid according to the W3C Baggage
// specification.
//
// If there are duplicate list-members contained in baggage, the last one
// defined (reading left-to-right) will be the only one kept. This diverges
// from the W3C Baggage specification which allows duplicate list-members, but
// conforms to the OpenTelemetry Baggage specification.
//
// If the raw baggage-string exceeds the maximum allowed bytes (8192), an
// empty Baggage and an error are returned.
//
// Otherwise, members are parsed left-to-right and accumulated until one of
// the following conditions is reached, at which point parsing stops and an
// error is returned alongside the partial result:
//   - accepting the next member would cause the encoded baggage to exceed
//     8192 bytes, or
//   - the baggage already contains 64 distinct keys.
//
// Invalid members are skipped and the error is returned along with the
// partial result containing the valid members.
export function parse(b_str: string) -> (Baggage, Error) {
    if b_str == "" {
        return (Baggage {}, nil)
    }
    {
        let n = b_str.length()
        if n > MAX_BYTES_PER_BAGGAGE_STRING {
            return (Baggage {}, fmt::errorf("%w: %d", err_baggage_bytes, n))
        }
    }
    let mutable b = make(baggage::List)
    let mutable sizes = ({string: integer})::new()
    let mutable total_bytes: integer = 0
    let mutable parse_errors: integer = 0
    let mutable truncate_err: Error = nil
    for member_str in strings::split_seq(b_str, LIST_DELIMITER) {
        if b.length() >= MAX_MEMBERS {
            truncate_err = errors::join(truncate_err, err_member_number)
            break
        }
        let (m, err) = parse_member(member_str)
        if err != nil {
            parse_errors += 1
            if parse_errors <= MAX_PARSE_ERRORS {
                truncate_err = errors::join(truncate_err, err)
            }
            continue
        }
        let mutable member_bytes = m.string().length()
        let (_, existing_key) = b[m.key_field]
        if not existing_key and (b.length() > 0) {
            member_bytes += 1
        }
        let mutable new_total_bytes: integer = 0
        {
            let (old_size, exists) = sizes[m.key_field]
            if exists {
                new_total_bytes = (total_bytes - old_size) + member_bytes
            } else {
                new_total_bytes = total_bytes + member_bytes
            }
        }
        if new_total_bytes > MAX_BYTES_PER_BAGGAGE_STRING {
            truncate_err = errors::join(truncate_err, err_baggage_bytes)
            break
        }
        b[m.key_field] = baggage::Item { value: m.value_field, properties: m.properties_field.as_internal() }
        sizes[m.key_field] = member_bytes
        total_bytes = new_total_bytes
    }
    {
        let dropped = parse_errors - MAX_PARSE_ERRORS
        if dropped > 0 {
            truncate_err = errors::join(truncate_err, fmt::errorf("and %d more invalid member(s)", dropped))
        }
    }
    if b.length() == 0 {
        return (Baggage {}, truncate_err)
    }
    return (Baggage { list: b }, truncate_err)
}

// Member returns the baggage list-member identified by key.
//
// If there is no list-member matching the passed key the returned Member will
// be a zero-value Member.
// The returned member is not validated, as we assume the validation happened
// when it was added to the Baggage.
export function (b: Baggage).member(key: string) -> Member {
    let (v, ok) = b.list[key]
    if not ok {
        return new_invalid_member()
    }
    return Member { key_field: key, value_field: v.value, properties_field: from_internal_properties(v.properties), has_data: true }
}

// Members returns all the baggage list-members.
// The order of the returned list-members is not significant.
//
// The returned members are not validated, as we assume the validation happened
// when they were added to the Baggage.
export function (b: Baggage).members() -> [Member] {
    if b.list.length() == 0 {
        return nil
    }
    let mutable members = ([Member])::with_capacity(b.list.length())
    for (k, v) in b.list {
        members = members.appending(Member { key_field: k, value_field: v.value, properties_field: from_internal_properties(v.properties), has_data: true })
    }
    return members
}

// SetMember returns a copy of the Baggage with the member included. If the
// baggage contains a Member with the same key, the existing Member is
// replaced.
//
// If member is invalid according to the W3C Baggage specification, an error
// is returned with the original Baggage.
export function (b: Baggage).set_member(member: Member) -> (Baggage, Error) {
    if not member.has_data {
        return (b, err_invalid_member)
    }
    let mutable n = b.list.length()
    {
        let (_, ok) = b.list[member.key_field]
        if not ok {
            n += 1
        }
    }
    let mutable list = make(baggage::List, n)
    for (k, v) in b.list {
        if k == member.key_field {
            continue
        }
        list[k] = v
    }
    list[member.key_field] = baggage::Item { value: member.value_field, properties: member.properties_field.as_internal() }
    return (Baggage { list: list }, nil)
}

// DeleteMember returns a copy of the Baggage with the list-member identified
// by key removed.
export function (b: Baggage).delete_member(key: string) -> Baggage {
    let mutable n = b.list.length()
    {
        let (_, ok) = b.list[key]
        if ok {
            n -= 1
        }
    }
    let mutable list = make(baggage::List, n)
    for (k, v) in b.list {
        if k == key {
            continue
        }
        list[k] = v
    }
    return Baggage { list: list }
}

// Len returns the number of list-members in the Baggage.
export function (b: Baggage).len() -> integer {
    return b.list.length()
}

// String encodes Baggage into a header string compliant with the W3C Baggage
// specification.
// It would ignore members where the member key is invalid with the W3C Baggage
// specification. This could happen for a UTF-8 key, as it may contain
// invalid characters.
export function (b: Baggage).string() -> string {
    let mutable members = ([string])::with_capacity(b.list.length())
    for (k, v) in b.list {
        let s = Member { key_field: k, value_field: v.value, properties_field: from_internal_properties(v.properties) }.string()
        if s != "" {
            members = members.appending(s)
        }
    }
    return strings::join(members, LIST_DELIMITER)
}

// parsePropertyInternal attempts to decode a Property from the passed string.
// It follows the spec at https://www.w3.org/TR/baggage/#definition.
function parse_property_internal(s: string) -> (Property, boolean) {
    let mutable p: Property = Property {}
    _ = p
    let mutable ok: boolean = false
    _ = ok
    let mutable index = skip_space(s, 0)
    let key_start = index
    let mutable key_end = index
    for c in s[key_start..] {
        if not validate_key_char(c) {
            break
        }
        key_end += 1
    }
    if key_start == key_end {
        return (p, ok)
    }
    index = skip_space(s, key_end)
    if index == s.length() {
        ok = true
        p.key_field = s[key_start..<key_end]
        return (p, ok)
    }
    if s[index] != KEY_VALUE_DELIMITER[0] {
        return (p, ok)
    }
    index = skip_space(s, index + 1)
    let value_start = index
    let mutable value_end = index
    for c_1 in s[value_start..] {
        if not validate_value_char(c_1) {
            break
        }
        value_end += 1
    }
    index = skip_space(s, value_end)
    if index != s.length() {
        return (p, ok)
    }
    let raw_val = s[value_start..<value_end]
    let (unescape_val, err) = url::path_unescape(raw_val)
    if err != nil {
        return (p, ok)
    }
    let value = replace_invalid_utf8_sequences(raw_val.length(), unescape_val)
    ok = true
    p.key_field = s[key_start..<key_end]
    p.has_value = true
    p.value_field = value
    return (p, ok)
}

function skip_space(s: string, offset: integer) -> integer {
    let mutable i = offset
    while i < s.length() {
        let c = s[i]
        if (c != ' ') and (c != '\t') {
            break
        }
        i += 1
    }
    return i
}

let safe_key_charset = ([boolean; utf8::RUNE_SELF]) { '#': true, '$': true, '%': true, '&': true, '\'': true, '0': true, '1': true, '2': true, '3': true, '4': true, '5': true, '6': true, '7': true, '8': true, '9': true, 'A': true, 'B': true, 'C': true, 'D': true, 'E': true, 'F': true, 'G': true, 'H': true, 'I': true, 'J': true, 'K': true, 'L': true, 'M': true, 'N': true, 'O': true, 'P': true, 'Q': true, 'R': true, 'S': true, 'T': true, 'U': true, 'V': true, 'W': true, 'X': true, 'Y': true, 'Z': true, '^': true, '_': true, '`': true, 'a': true, 'b': true, 'c': true, 'd': true, 'e': true, 'f': true, 'g': true, 'h': true, 'i': true, 'j': true, 'k': true, 'l': true, 'm': true, 'n': true, 'o': true, 'p': true, 'q': true, 'r': true, 's': true, 't': true, 'u': true, 'v': true, 'w': true, 'x': true, 'y': true, 'z': true, '!': true, '*': true, '+': true, '-': true, '.': true, '|': true, '~': true }

// validateBaggageName checks if the string is a valid OpenTelemetry Baggage name.
// Baggage name is a valid, non-empty UTF-8 string.
function validate_baggage_name(s: string) -> boolean {
    if s == "" {
        return false
    }
    return utf8::valid_string(s)
}

// validateBaggageValue checks if the string is a valid OpenTelemetry Baggage value.
// Baggage value is a valid UTF-8 strings.
// Empty string is also a valid UTF-8 string.
function validate_baggage_value(s: string) -> boolean {
    return utf8::valid_string(s)
}

// validateKey checks if the string is a valid W3C Baggage key.
function validate_key(s: string) -> boolean {
    if s == "" {
        return false
    }
    for c in s {
        if not validate_key_char(c) {
            return false
        }
    }
    return true
}

function validate_key_char(c: int32) -> boolean {
    return (c >= 0) and (c < (utf8::RUNE_SELF as int32)) and safe_key_charset[c]
}

// validateValue checks if the string is a valid W3C Baggage value.
function validate_value(s: string) -> boolean {
    for c in s {
        if not validate_value_char(c) {
            return false
        }
    }
    return true
}

let safe_value_charset = ([boolean; utf8::RUNE_SELF]) { '!': true, '#': true, '$': true, '%': true, '&': true, '\'': true, '(': true, ')': true, '*': true, '+': true, '-': true, '.': true, '/': true, '0': true, '1': true, '2': true, '3': true, '4': true, '5': true, '6': true, '7': true, '8': true, '9': true, ':': true, '<': true, '=': true, '>': true, '?': true, '@': true, 'A': true, 'B': true, 'C': true, 'D': true, 'E': true, 'F': true, 'G': true, 'H': true, 'I': true, 'J': true, 'K': true, 'L': true, 'M': true, 'N': true, 'O': true, 'P': true, 'Q': true, 'R': true, 'S': true, 'T': true, 'U': true, 'V': true, 'W': true, 'X': true, 'Y': true, 'Z': true, '[': true, ']': true, '^': true, '_': true, '`': true, 'a': true, 'b': true, 'c': true, 'd': true, 'e': true, 'f': true, 'g': true, 'h': true, 'i': true, 'j': true, 'k': true, 'l': true, 'm': true, 'n': true, 'o': true, 'p': true, 'q': true, 'r': true, 's': true, 't': true, 'u': true, 'v': true, 'w': true, 'x': true, 'y': true, 'z': true, '{': true, '|': true, '}': true, '~': true }

function validate_value_char(c: int32) -> boolean {
    return (c >= 0) and (c < (utf8::RUNE_SELF as int32)) and safe_value_charset[c]
}

// valueEscape escapes the string so it can be safely placed inside a baggage value,
// replacing special characters with %XX sequences as needed.
//
// The implementation is based on:
// https://github.com/golang/go/blob/f6509cf5cdbb5787061b784973782933c47f1782/src/net/url/url.go#L285.
function value_escape(s: string) -> string {
    let mutable hex_count = 0
    {
        let mutable i = 0
        while i < s.length() {
            let c = s[i]
            if should_escape(c) {
                hex_count += 1
            }
            i += 1
        }
    }
    if hex_count == 0 {
        return s
    }
    let buf: [byte; 64] = ([byte; 64])::zero()
    let mutable t: [byte] = nil
    let required = s.length() + (2 * hex_count)
    if required <= buf.length() {
        t = buf[..<required]
    } else {
        t = ([byte])::with_length(required)
    }
    let mutable j = 0
    {
        let mutable i_1 = 0
        while i_1 < s.length() {
            let c_1 = s[i_1]
            if should_escape(s[i_1]) {
                const UPPERHEX = "0123456789ABCDEF"
                t[j] = '%'
                t[j + 1] = UPPERHEX[c_1 >> 4]
                t[j + 2] = UPPERHEX[c_1 & 15]
                j += 3
            } else {
                t[j] = c_1
                j += 1
            }
            i_1 += 1
        }
    }
    return (t as string)
}

// shouldEscape returns true if the specified byte should be escaped when
// appearing in a baggage value string.
function should_escape(c: byte) -> boolean {
    if c == '%' {
        return true
    }
    return not validate_value_char((c as int32))
}

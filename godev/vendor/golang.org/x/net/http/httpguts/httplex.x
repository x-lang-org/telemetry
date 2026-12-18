// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module httpguts

import net
import strings
import unicode.utf8
import "golang.org/x/net/idna"

let is_token_table = ([boolean; 256]) { '!': true, '#': true, '$': true, '%': true, '&': true, '\'': true, '*': true, '+': true, '-': true, '.': true, '0': true, '1': true, '2': true, '3': true, '4': true, '5': true, '6': true, '7': true, '8': true, '9': true, 'A': true, 'B': true, 'C': true, 'D': true, 'E': true, 'F': true, 'G': true, 'H': true, 'I': true, 'J': true, 'K': true, 'L': true, 'M': true, 'N': true, 'O': true, 'P': true, 'Q': true, 'R': true, 'S': true, 'T': true, 'U': true, 'W': true, 'V': true, 'X': true, 'Y': true, 'Z': true, '^': true, '_': true, '`': true, 'a': true, 'b': true, 'c': true, 'd': true, 'e': true, 'f': true, 'g': true, 'h': true, 'i': true, 'j': true, 'k': true, 'l': true, 'm': true, 'n': true, 'o': true, 'p': true, 'q': true, 'r': true, 's': true, 't': true, 'u': true, 'v': true, 'w': true, 'x': true, 'y': true, 'z': true, '|': true, '~': true }

export function is_token_rune(r: character) -> boolean {
    return (r < utf8::RUNE_SELF) and is_token_table[(r as byte)]
}

// HeaderValuesContainsToken reports whether any string in values
// contains the provided token, ASCII case-insensitively.
export function header_values_contains_token(values: [string], token: string) -> boolean {
    for v in values {
        if header_value_contains_token(v, token) {
            return true
        }
    }
    return false
}

// isOWS reports whether b is an optional whitespace byte, as defined
// by RFC 7230 section 3.2.3.
function is_ows(b: byte) -> boolean {
    return (b == ' ') or (b == '\t')
}

// trimOWS returns x with all optional whitespace removes from the
// beginning and end.
function trim_ows(mutable x: string) -> string {
    while (x.length() > 0) and is_ows(x[0]) {
        x = x[1..]
    }
    while (x.length() > 0) and is_ows(x[x.length() - 1]) {
        x = x[..<x.length() - 1]
    }
    return x
}

// headerValueContainsToken reports whether v (assumed to be a
// 0#element, in the ABNF extension described in RFC 7230 section 7)
// contains token amongst its comma-separated tokens, ASCII
// case-insensitively.
function header_value_contains_token(mutable v: string, token: string) -> boolean {
    {
        let mutable comma = strings::index_byte(v, ',')
        while comma != -1 {
            if token_equal(trim_ows(v[..<comma]), token) {
                return true
            }
            v = v[comma + 1..]
            comma = strings::index_byte(v, ',')
        }
    }
    return token_equal(trim_ows(v), token)
}

// lowerASCII returns the ASCII lowercase version of b.
function lower_ascii(b: byte) -> byte {
    if ('A' <= b) and (b <= 'Z') {
        return b + ('a' - 'A')
    }
    return b
}

// tokenEqual reports whether t1 and t2 are equal, ASCII case-insensitively.
function token_equal(t1: string, t2: string) -> boolean {
    if t1.length() != t2.length() {
        return false
    }
    for (i, b) in t1 {
        if b >= utf8::RUNE_SELF {
            return false
        }
        if lower_ascii((b as byte)) != lower_ascii(t2[i]) {
            return false
        }
    }
    return true
}

// isLWS reports whether b is linear white space, according
// to http://www.w3.org/Protocols/rfc2616/rfc2616-sec2.html#sec2.2
//
//	LWS            = [CRLF] 1*( SP | HT )
function is_lws(b: byte) -> boolean {
    return (b == ' ') or (b == '\t')
}

// isCTL reports whether b is a control byte, according
// to http://www.w3.org/Protocols/rfc2616/rfc2616-sec2.html#sec2.2
//
//	CTL            = <any US-ASCII control character
//	                 (octets 0 - 31) and DEL (127)>
function is_ctl(b: byte) -> boolean {
    const DEL = 0x7f
    return (b < ' ') or (b == DEL)
}

// ValidHeaderFieldName reports whether v is a valid HTTP/1.x header name.
// HTTP/2 imposes the additional restriction that uppercase ASCII
// letters are not allowed.
//
// RFC 7230 says:
//
//	header-field   = field-name ":" OWS field-value OWS
//	field-name     = token
//	token          = 1*tchar
//	tchar = "!" / "#" / "$" / "%" / "&" / "'" / "*" / "+" / "-" / "." /
//	        "^" / "_" / "`" / "|" / "~" / DIGIT / ALPHA
export function valid_header_field_name(v: string) -> boolean {
    if v.length() == 0 {
        return false
    }
    {
        let mutable i = 0
        while i < v.length() {
            if not is_token_table[v[i]] {
                return false
            }
            i += 1
        }
    }
    return true
}

// ValidHostHeader reports whether h is a valid host header.
export function valid_host_header(h: string) -> boolean {
    {
        let mutable i = 0
        while i < h.length() {
            if not valid_host_byte[h[i]] {
                return false
            }
            i += 1
        }
    }
    return true
}

// See the validHostHeader comment.
let valid_host_byte = ([boolean; 256]) { '0': true, '1': true, '2': true, '3': true, '4': true, '5': true, '6': true, '7': true, '8': true, '9': true, 'a': true, 'b': true, 'c': true, 'd': true, 'e': true, 'f': true, 'g': true, 'h': true, 'i': true, 'j': true, 'k': true, 'l': true, 'm': true, 'n': true, 'o': true, 'p': true, 'q': true, 'r': true, 's': true, 't': true, 'u': true, 'v': true, 'w': true, 'x': true, 'y': true, 'z': true, 'A': true, 'B': true, 'C': true, 'D': true, 'E': true, 'F': true, 'G': true, 'H': true, 'I': true, 'J': true, 'K': true, 'L': true, 'M': true, 'N': true, 'O': true, 'P': true, 'Q': true, 'R': true, 'S': true, 'T': true, 'U': true, 'V': true, 'W': true, 'X': true, 'Y': true, 'Z': true, '!': true, '$': true, '%': true, '&': true, '(': true, ')': true, '*': true, '+': true, ',': true, '-': true, '.': true, ':': true, ';': true, '=': true, '[': true, '\'': true, ']': true, '_': true, '~': true }

// ValidHeaderFieldValue reports whether v is a valid "field-value" according to
// http://www.w3.org/Protocols/rfc2616/rfc2616-sec4.html#sec4.2 :
//
//	message-header = field-name ":" [ field-value ]
//	field-value    = *( field-content | LWS )
//	field-content  = <the OCTETs making up the field-value
//	                 and consisting of either *TEXT or combinations
//	                 of token, separators, and quoted-string>
//
// http://www.w3.org/Protocols/rfc2616/rfc2616-sec2.html#sec2.2 :
//
//	TEXT           = <any OCTET except CTLs,
//	                  but including LWS>
//	LWS            = [CRLF] 1*( SP | HT )
//	CTL            = <any US-ASCII control character
//	                 (octets 0 - 31) and DEL (127)>
//
// RFC 7230 says:
//
//	field-value    = *( field-content / obs-fold )
//	obj-fold       =  N/A to http2, and deprecated
//	field-content  = field-vchar [ 1*( SP / HTAB ) field-vchar ]
//	field-vchar    = VCHAR / obs-text
//	obs-text       = %x80-FF
//	VCHAR          = "any visible [USASCII] character"
//
// http2 further says: "Similarly, HTTP/2 allows header field values
// that are not valid. While most of the values that can be encoded
// will not alter header field parsing, carriage return (CR, ASCII
// 0xd), line feed (LF, ASCII 0xa), and the zero character (NUL, ASCII
// 0x0) might be exploited by an attacker if they are translated
// verbatim. Any request or response that contains a character not
// permitted in a header field value MUST be treated as malformed
// (Section 8.1.2.6). Valid characters are defined by the
// field-content ABNF rule in Section 3.2 of [RFC7230]."
//
// This function does not (yet?) properly handle the rejection of
// strings that begin or end with SP or HTAB.
export function valid_header_field_value(v: string) -> boolean {
    {
        let mutable i = 0
        while i < v.length() {
            let b = v[i]
            if is_ctl(b) and not is_lws(b) {
                return false
            }
            i += 1
        }
    }
    return true
}

function is_ascii(s: string) -> boolean {
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] >= utf8::RUNE_SELF {
                return false
            }
            i += 1
        }
    }
    return true
}

// PunycodeHostPort returns the IDNA Punycode version
// of the provided "host" or "host:port" string.
export function punycode_host_port(v: string) -> (string, Error) {
    if is_ascii(v) {
        return (v, nil)
    }
    let (mutable host, mutable port, mutable err) = net::split_host_port(v)
    if err != nil {
        host = v
        port = ""
    }
    (host, err) = idna::to_ascii(host)
    if err != nil {
        return ("", err)
    }
    if port == "" {
        return (host, nil)
    }
    return (net::join_host_port(host, port), nil)
}

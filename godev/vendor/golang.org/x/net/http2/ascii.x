// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module http2

import strings

// asciiEqualFold is strings.EqualFold, ASCII only. It reports whether s and t
// are equal, ASCII-case-insensitively.
function ascii_equal_fold(s: string, t: string) -> boolean {
    if s.length() != t.length() {
        return false
    }
    {
        let mutable i = 0
        while i < s.length() {
            if lower(s[i]) != lower(t[i]) {
                return false
            }
            i += 1
        }
    }
    return true
}

// lower returns the ASCII lowercase version of b.
function lower(b: byte) -> byte {
    if ('A' <= b) and (b <= 'Z') {
        return b + ('a' - 'A')
    }
    return b
}

// isASCIIPrint returns whether s is ASCII and printable according to
// https://tools.ietf.org/html/rfc20#section-4.2.
function is_ascii_print(s: string) -> boolean {
    {
        let mutable i = 0
        while i < s.length() {
            if (s[i] < ' ') or (s[i] > '~') {
                return false
            }
            i += 1
        }
    }
    return true
}

// isASCII returns whether s is ASCII.
function is_ascii(s: string) -> boolean {
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] > 0x7f {
                return false
            }
            i += 1
        }
    }
    return true
}

// asciiToLower returns the lowercase version of s if s is ASCII and printable,
// and whether or not it was.
function ascii_to_lower(s: string) -> (string, boolean) {
    if not is_ascii_print(s) {
        return ("", false)
    }
    return (strings::to_lower(s), true)
}

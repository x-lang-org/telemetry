// Copyright 2019, The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module cmp

import bytes
import fmt
import math.rand
import strings
import time
import unicode.utf8
import "github.com/google/go-cmp/cmp/internal/flags"

let rand_bool = rand::new(rand::new_source(time::now().unix())).intn(2) == 0

const MAX_COLUMN_LENGTH = 80

type IndentMode = integer

function (n: IndentMode).append_indent(mutable b: [byte], d: DiffMode) -> [byte] {
    if flags::deterministic or rand_bool {
        when d is {
            DIFF_UNKNOWN | DIFF_IDENTICAL => {
                b = b.extend("  ")
            }
            DIFF_REMOVED => {
                b = b.extend("- ")
            }
            DIFF_INSERTED => {
                b = b.extend("+ ")
            }
        }
    } else {
        when d is {
            DIFF_UNKNOWN | DIFF_IDENTICAL => {
                b = b.extend("  ")
            }
            DIFF_REMOVED => {
                b = b.extend("- ")
            }
            DIFF_INSERTED => {
                b = b.extend("+ ")
            }
        }
    }
    return (n as RepeatCount).append_char(b, '\t')
}

type RepeatCount = integer

function (mutable n: RepeatCount).append_char(mutable b: [byte], c: byte) -> [byte] {
    while n > 0 {
        b = b.appending(c)
        n -= 1
    }
    return b
}

// textNode is a simplified tree-based representation of structured text.
// Possible node types are textWrap, textList, or textLine.
interface TextNode {
    function len() -> integer
    function equal(TextNode) -> boolean
    function string() -> string
    private function format_compact_to([byte], DiffMode) -> ([byte], TextNode)
    private function format_expanded_to([byte], DiffMode, IndentMode) -> [byte]
}

// textWrap is a wrapper that concatenates a prefix and/or a suffix
// to the underlying node.
struct TextWrap {
    export prefix: string `json:"Prefix" xml:"Prefix,xdefault"`,
    export value: TextNode `json:"Value" xml:"Value,xdefault"`,
    export suffix: string `json:"Suffix" xml:"Suffix,xdefault"`,
    export metadata: any `json:"Metadata" xml:"Metadata,xdefault"`,
}

export function (s: &TextWrap).len() -> integer {
    return s.prefix.length() + s.value.len() + s.suffix.length()
}

export function (s1: &TextWrap).equal(s2: TextNode) -> boolean {
    {
        let (s2_1, ok) = try_as<&TextWrap>(s2)
        if ok {
            return (s1.prefix == s2_1.prefix) and s1.value.equal(s2_1.value) and (s1.suffix == s2_1.suffix)
        }
    }
    return false
}

export function (s: &TextWrap).string() -> string {
    let d: DiffMode = 0
    let n: IndentMode = 0
    let (_, s2) = s.format_compact_to(nil, d)
    let mutable b = n.append_indent(nil, d)
    b = s2.format_expanded_to(b, d, n)
    b = b.appending('\n')
    return (b as string)
}

function (mutable s: &TextWrap).format_compact_to(mutable b: [byte], d: DiffMode) -> ([byte], TextNode) {
    let n0 = b.length()
    b = b.extend(s.prefix)
    (b, s.value) = s.value.format_compact_to(b, d)
    b = b.extend(s.suffix)
    {
        let (_, ok) = try_as<TextLine>(s.value)
        if ok {
            return (b, (b[n0..] as TextLine))
        }
    }
    return (b, s)
}

function (s: &TextWrap).format_expanded_to(mutable b: [byte], d: DiffMode, n: IndentMode) -> [byte] {
    b = b.extend(s.prefix)
    b = s.value.format_expanded_to(b, d, n)
    b = b.extend(s.suffix)
    return b
}

// textList is a comma-separated list of textWrap or textLine nodes.
// The list may be formatted as multi-lines or single-line at the discretion
// of the textList.formatCompactTo method.
type TextList = [TextRecord]

struct TextRecord {
    export diff: DiffMode `json:"Diff" xml:"Diff,xdefault"`,
    export key: string `json:"Key" xml:"Key,xdefault"`,
    export value: TextNode `json:"Value" xml:"Value,xdefault"`,
    export elide_comma: boolean `json:"ElideComma" xml:"ElideComma,xdefault"`,
    export comment: fmt::Stringer `json:"Comment" xml:"Comment,xdefault"`,
}

// AppendEllipsis appends a new ellipsis node to the list if none already
// exists at the end. If cs is non-zero it coalesces the statistics with the
// previous diffStats.
export function (s: &TextList).append_ellipsis(ds: DiffStats) {
    let has_stats = not ds.is_zero()
    if ((*s).length() == 0) or not (*s)[(*s).length() - 1].value.equal(text_ellipsis) {
        if has_stats {
            *s = (*s).appending(TextRecord { value: text_ellipsis, elide_comma: true, comment: ds })
        } else {
            *s = (*s).appending(TextRecord { value: text_ellipsis, elide_comma: true })
        }
        return
    }
    if has_stats {
        (*s)[(*s).length() - 1].comment = assert_as<DiffStats>((*s)[(*s).length() - 1].comment).append(ds)
    }
}

export function (s: TextList).len() -> integer {
    let mutable n: integer = 0
    _ = n
    for (i, r) in s {
        n += r.key.length()
        if r.key != "" {
            n += ": ".length()
        }
        n += r.value.len()
        if i < (s.length() - 1) {
            n += ", ".length()
        }
    }
    return n
}

export function (s1: TextList).equal(s2: TextNode) -> boolean {
    {
        let (s2_1, ok) = try_as<TextList>(s2)
        if ok {
            if s1.length() != s2_1.length() {
                return false
            }
            for i in 0..<s1.length() {
                let (r1, r2) = (s1[i], s2_1[i])
                if not ((r1.diff == r2.diff) and (r1.key == r2.key) and r1.value.equal(r2.value) and (r1.comment == r2.comment)) {
                    return false
                }
            }
            return true
        }
    }
    return false
}

export function (s: TextList).string() -> string {
    return (&TextWrap { prefix: "{", value: s, suffix: "}" }).string()
}

function (mutable s: TextList).format_compact_to(mutable b: [byte], d: DiffMode) -> ([byte], TextNode) {
    s = (nil as TextList).extend(s)
    let n0 = b.length()
    let mutable multi_line: boolean = false
    for (i, r) in s {
        if (r.diff == DIFF_INSERTED) or (r.diff == DIFF_REMOVED) {
            multi_line = true
        }
        b = b.extend(r.key)
        if r.key != "" {
            b = b.extend(": ")
        }
        (b, s[i].value) = r.value.format_compact_to(b, d | r.diff)
        {
            let (_, ok) = try_as<TextLine>(s[i].value)
            if not ok {
                multi_line = true
            }
        }
        if r.comment != nil {
            multi_line = true
        }
        if i < (s.length() - 1) {
            b = b.extend(", ")
        }
    }
    if ((d == DIFF_INSERTED) or (d == DIFF_REMOVED)) and (b[n0..].length() > MAX_COLUMN_LENGTH) {
        multi_line = true
    }
    if not multi_line {
        return (b, (b[n0..] as TextLine))
    }
    return (b, s)
}

function (s: TextList).format_expanded_to(mutable b: [byte], d: DiffMode, mutable n: IndentMode) -> [byte] {
    let align_key_lens = s.align_lens(function(r: TextRecord) -> boolean {
        let (_, is_line) = try_as<TextLine>(r.value)
        return (r.key == "") or not is_line
    }, function(r_1: TextRecord) -> integer {
        return utf8::rune_count_in_string(r_1.key)
    })
    let align_value_lens = s.align_lens(function(r_2: TextRecord) -> boolean {
        let (_, is_line_1) = try_as<TextLine>(r_2.value)
        return not is_line_1 or r_2.value.equal(text_ellipsis) or (r_2.comment == nil)
    }, function(r_3: TextRecord) -> integer {
        return utf8::rune_count(assert_as<TextLine>(r_3.value))
    })
    let mutable is_simple: boolean = false
    for r_4 in s {
        let (_, is_line_2) = try_as<TextLine>(r_4.value)
        is_simple = (r_4.diff == 0) and (r_4.key == "") and is_line_2 and (r_4.comment == nil)
        if not is_simple {
            break
        }
    }
    if is_simple {
        n += 1
        let mutable batch: [byte] = nil
        let emit_batch = function() {
            if batch.length() > 0 {
                b = n.append_indent(b.appending('\n'), d)
                b = b.extend(bytes::trim_right(batch, " "))
                batch = batch[..<0]
            }
        }
        for r_5 in s {
            let line = assert_as<TextLine>(r_5.value)
            if (batch.length() + line.length() + ", ".length()) > MAX_COLUMN_LENGTH {
                emit_batch()
            }
            batch = batch.extend(line)
            batch = batch.extend(", ")
        }
        emit_batch()
        n -= 1
        return n.append_indent(b.appending('\n'), d)
    }
    n += 1
    for (i, r_6) in s {
        b = n.append_indent(b.appending('\n'), d | r_6.diff)
        if r_6.key != "" {
            b = b.extend(r_6.key + ": ")
        }
        b = align_key_lens[i].append_char(b, ' ')
        b = r_6.value.format_expanded_to(b, d | r_6.diff, n)
        if not r_6.elide_comma {
            b = b.appending(',')
        }
        b = align_value_lens[i].append_char(b, ' ')
        if r_6.comment != nil {
            b = b.extend(" // " + r_6.comment.string())
        }
    }
    n -= 1
    return n.append_indent(b.appending('\n'), d)
}

function (s: TextList).align_lens(skip_func: (TextRecord) -> boolean, len_func: (TextRecord) -> integer) -> [RepeatCount] {
    let mutable start_idx: integer = 0
    let mutable end_idx: integer = 0
    let mutable max_len: integer = 0
    let mutable lens = ([RepeatCount])::with_length(s.length())
    for (i, r) in s {
        if skip_func(r) {
            {
                let mutable j = start_idx
                while (j < end_idx) and (j < s.length()) {
                    lens[j] = ((max_len - len_func(s[j])) as RepeatCount)
                    j += 1
                }
            }
            (start_idx, end_idx, max_len) = (i + 1, i + 1, 0)
        } else {
            if max_len < len_func(r) {
                max_len = len_func(r)
            }
            end_idx = i + 1
        }
    }
    {
        let mutable j_1 = start_idx
        while (j_1 < end_idx) and (j_1 < s.length()) {
            lens[j_1] = ((max_len - len_func(s[j_1])) as RepeatCount)
            j_1 += 1
        }
    }
    return lens
}

// textLine is a single-line segment of text and is always a leaf node
// in the textNode tree.
type TextLine = [byte]

let text_nil = ("nil" as TextLine)
let text_ellipsis = ("..." as TextLine)

export function (s: TextLine).len() -> integer {
    return s.length()
}

export function (s1: TextLine).equal(s2: TextNode) -> boolean {
    {
        let (s2_1, ok) = try_as<TextLine>(s2)
        if ok {
            return bytes::equal((s1 as [byte]), (s2_1 as [byte]))
        }
    }
    return false
}

export function (s: TextLine).string() -> string {
    return (s as string)
}

function (s: TextLine).format_compact_to(b: [byte], d: DiffMode) -> ([byte], TextNode) {
    return (b.extend(s), s)
}

function (s: TextLine).format_expanded_to(b: [byte], _: DiffMode, _: IndentMode) -> [byte] {
    return b.extend(s)
}

struct DiffStats {
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export num_ignored: integer `json:"NumIgnored" xml:"NumIgnored,xdefault"`,
    export num_identical: integer `json:"NumIdentical" xml:"NumIdentical,xdefault"`,
    export num_removed: integer `json:"NumRemoved" xml:"NumRemoved,xdefault"`,
    export num_inserted: integer `json:"NumInserted" xml:"NumInserted,xdefault"`,
    export num_modified: integer `json:"NumModified" xml:"NumModified,xdefault"`,
}

export function (mutable s: DiffStats).is_zero() -> boolean {
    s.name = ""
    return s == DiffStats {}
}

export function (s: DiffStats).num_diff() -> integer {
    return s.num_removed + s.num_inserted + s.num_modified
}

export function (mutable s: DiffStats).append(ds: DiffStats) -> DiffStats {
    assert(s.name == ds.name)
    s.num_ignored += ds.num_ignored
    s.num_identical += ds.num_identical
    s.num_removed += ds.num_removed
    s.num_inserted += ds.num_inserted
    s.num_modified += ds.num_modified
    return s
}

// String prints a humanly-readable summary of coalesced records.
//
// Example:
//
//	diffStats{Name: "Field", NumIgnored: 5}.String() => "5 ignored fields"
export function (s: DiffStats).string() -> string {
    let mutable ss: [string] = nil
    let mutable sum: integer = 0
    let labels = ([string; 5]) { "ignored", "identical", "removed", "inserted", "modified" }
    let counts = ([integer; 5]) { s.num_ignored, s.num_identical, s.num_removed, s.num_inserted, s.num_modified }
    for (i, n) in counts {
        if n > 0 {
            ss = ss.appending(fmt::sprintf("%d %v", n, labels[i]))
        }
        sum += n
    }
    let mutable name = s.name
    if sum > 1 {
        name += "s"
        if strings::has_suffix(name, "ys") {
            name = name[..<name.length() - 2] + "ies"
        }
    }
    {
        let n_1 = ss.length()
        when n_1 is {
            0 => {
                return ""
            }
            1 | 2 => {
                return strings::join(ss, " and ") + " " + name
            }
            _ => {
                return strings::join(ss[..<n_1 - 1], ", ") + ", and " + ss[n_1 - 1] + " " + name
            }
        }
    }
}

type CommentString = string

export function (s: CommentString).string() -> string {
    return (s as string)
}

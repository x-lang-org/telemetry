module text

import bytes
import "github.com/yuin/goldmark/util"

let space = (" " as [byte])

// A Segment struct holds information about source positions.
export struct Segment {
    export start: integer `json:"Start" xml:"Start,xdefault"`,
    export stop: integer `json:"Stop" xml:"Stop,xdefault"`,
    export padding: integer `json:"Padding" xml:"Padding,xdefault"`,
}

// NewSegment return a new Segment.
export function new_segment(start: integer, stop: integer) -> Segment {
    return Segment { start: start, stop: stop, padding: 0 }
}

// NewSegmentPadding returns a new Segment with the given padding.
export function new_segment_padding(start: integer, stop: integer, n: integer) -> Segment {
    return Segment { start: start, stop: stop, padding: n }
}

// Value returns a value of the segment.
export function (t: &Segment).value(buffer: [byte]) -> [byte] {
    if t.padding == 0 {
        return buffer[t.start..<t.stop]
    }
    let mutable result = ([byte])::with_capacity(((t.padding + t.stop) - t.start) + 1)
    result = result.extend(bytes::repeat(space, t.padding))
    return result.extend(buffer[t.start..<t.stop])
}

// Len returns a length of the segment.
export function (t: &Segment).len() -> integer {
    return (t.stop - t.start) + t.padding
}

// Between returns a segment between this segment and the given segment.
export function (t: &Segment).between(other: Segment) -> Segment {
    if t.stop != other.stop {
        panic("invalid state")
    }
    return new_segment_padding(t.start, other.start, t.padding - other.padding)
}

// IsEmpty returns true if this segment is empty, otherwise false.
export function (t: &Segment).is_empty() -> boolean {
    return (t.start >= t.stop) and (t.padding == 0)
}

// TrimRightSpace returns a new segment by slicing off all trailing
// space characters.
export function (t: &Segment).trim_right_space(buffer: [byte]) -> Segment {
    let v = buffer[t.start..<t.stop]
    let l = util::trim_right_space_length(v)
    if l == v.length() {
        return new_segment(t.start, t.start)
    }
    return new_segment_padding(t.start, t.stop - l, t.padding)
}

// TrimLeftSpace returns a new segment by slicing off all leading
// space characters including padding.
export function (t: &Segment).trim_left_space(buffer: [byte]) -> Segment {
    let v = buffer[t.start..<t.stop]
    let l = util::trim_left_space_length(v)
    return new_segment(t.start + l, t.stop)
}

// TrimLeftSpaceWidth returns a new segment by slicing off leading space
// characters until the given width.
export function (t: &Segment).trim_left_space_width(mutable width: integer, buffer: [byte]) -> Segment {
    let mutable padding = t.padding
    while width > 0 {
        if padding == 0 {
            break
        }
        padding -= 1
        width -= 1
    }
    if width == 0 {
        return new_segment_padding(t.start, t.stop, padding)
    }
    let text = buffer[t.start..<t.stop]
    let mutable start = t.start
    for c in text {
        if (start >= (t.stop - 1)) or (width <= 0) {
            break
        }
        if c == ' ' {
            width -= 1
        } else if c == '\t' {
            width -= 4
        } else {
            break
        }
        start += 1
    }
    if width < 0 {
        padding = width * -1
    }
    return new_segment_padding(start, t.stop, padding)
}

// WithStart returns a new Segment with same value except Start.
export function (t: &Segment).with_start(v: integer) -> Segment {
    return new_segment_padding(v, t.stop, t.padding)
}

// WithStop returns a new Segment with same value except Stop.
export function (t: &Segment).with_stop(v: integer) -> Segment {
    return new_segment_padding(t.start, v, t.padding)
}

// ConcatPadding concats the padding to the given slice.
export function (t: &Segment).concat_padding(v: [byte]) -> [byte] {
    if t.padding > 0 {
        return v.extend(bytes::repeat(space, t.padding))
    }
    return v
}

// Segments is a collection of the Segment.
export struct Segments {
    values: [Segment],
}

// NewSegments return a new Segments.
export function new_segments() -> &Segments {
    return &Segments { values: nil }
}

// Append appends the given segment after the tail of the collection.
export function (mutable s: &Segments).append(t: Segment) {
    if s.values == nil {
        s.values = ([Segment])::with_capacity(20)
    }
    s.values = s.values.appending(t)
}

// AppendAll appends all elements of given segments after the tail of the collection.
export function (mutable s: &Segments).append_all(t: [Segment]) {
    if s.values == nil {
        s.values = ([Segment])::with_capacity(20)
    }
    s.values = s.values.extend(t)
}

// Len returns the length of the collection.
export function (s: &Segments).len() -> integer {
    if s.values == nil {
        return 0
    }
    return s.values.length()
}

// At returns a segment at the given index.
export function (s: &Segments).at(i: integer) -> Segment {
    return s.values[i]
}

// Set sets the given Segment.
export function (mutable s: &Segments).set(i: integer, v: Segment) {
    s.values[i] = v
}

// SetSliced replace the collection with a subsliced value.
export function (mutable s: &Segments).set_sliced(lo: integer, hi: integer) {
    s.values = s.values[lo..<hi]
}

// Sliced returns a subslice of the collection.
export function (s: &Segments).sliced(lo: integer, hi: integer) -> [Segment] {
    return s.values[lo..<hi]
}

// Clear delete all element of the collection.
export function (mutable s: &Segments).clear() {
    s.values = nil
}

// Unshift insert the given Segment to head of the collection.
export function (mutable s: &Segments).unshift(v: Segment) {
    s.values = s.values[0..<1].extend(s.values[0..])
    s.values[0] = v
}

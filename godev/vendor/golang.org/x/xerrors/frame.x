// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xerrors

import runtime

// A Frame contains part of a call stack.
export struct Frame {
    frames: [uintptr; 3],
}

// Caller returns a Frame that describes a frame on the caller's stack.
// The argument skip is the number of frames to skip over.
// Caller(0) returns the frame for the caller of Caller.
export function caller(skip: integer) -> Frame {
    let s: Frame = Frame {}
    runtime::callers(skip + 1, s.frames[..])
    return s
}

// location reports the file, line, and function of a frame.
//
// The returned function may be "" even if file and line are not.
function (f: Frame).location() -> (string, string, integer) {
    let frames = runtime::callers_frames(f.frames[..])
    {
        let (_, ok) = frames.next()
        if not ok {
            return ("", "", 0)
        }
    }
    let (fr, ok_1) = frames.next()
    if not ok_1 {
        return ("", "", 0)
    }
    return (fr.function, fr.file, fr.line)
}

// Format prints the stack as error detail.
// It should be called from an error's Format implementation
// after printing any other error detail.
export function (f: Frame).format(p: Printer) {
    if p.detail() {
        let (function_, file, line) = f.location()
        if function_ != "" {
            p.printf("%s\n    ", function_)
        }
        if file != "" {
            p.printf("%s:%d\n", file, line)
        }
    }
}

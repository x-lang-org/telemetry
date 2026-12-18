// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module slog

import errors
import fmt
import strconv
import strings
import sync.atomic

// A Level is the importance or severity of a log event.
// The higher the level, the more important or severe the event.
export type Level = integer

// Second, we wanted to make it easy to use levels to specify logger verbosity.
// Since a larger level means a more severe event, a logger that accepts events
// with smaller (or more negative) level means a more verbose logger. Logger
// verbosity is thus the negation of event severity, and the default verbosity
// of 0 accepts all events at least as severe as INFO.
//
// Third, we wanted some room between levels to accommodate schemes with named
// levels between ours. For example, Google Cloud Logging defines a Notice level
// between Info and Warn. Since there are only a few of these intermediate
// levels, the gap between the numbers need not be large. Our gap of 4 matches
// OpenTelemetry's mapping. Subtracting 9 from an OpenTelemetry level in the
// DEBUG, INFO, WARN and ERROR ranges converts it to the corresponding slog
// Level range. OpenTelemetry also has the names TRACE and FATAL, which slog
// does not. But those OpenTelemetry levels can still be represented as slog
// Levels by using the appropriate integers.
//
// Names for common levels.
export const LEVEL_DEBUG: Level = -4
export const LEVEL_INFO: Level = 0
export const LEVEL_WARN: Level = 4
export const LEVEL_ERROR: Level = 8

// String returns a name for the level.
// If the level has a name, then that name
// in uppercase is returned.
// If the level is between named values, then
// an integer is appended to the uppercased name.
// Examples:
//
//	LevelWarn.String() => "WARN"
//	(LevelInfo+2).String() => "INFO+2"
export function (l: Level).string() -> string {
    let str = function(base: string, val: Level) -> string {
        if val == 0 {
            return base
        }
        return fmt::sprintf("%s%+d", base, val)
    }
    when {
        (l < LEVEL_INFO) => {
            return str("DEBUG", l - LEVEL_DEBUG)
        }
        (l < LEVEL_WARN) => {
            return str("INFO", l - LEVEL_INFO)
        }
        (l < LEVEL_ERROR) => {
            return str("WARN", l - LEVEL_WARN)
        }
        _ => {
            return str("ERROR", l - LEVEL_ERROR)
        }
    }
}

// MarshalJSON implements [encoding/json.Marshaler]
// by quoting the output of [Level.String].
export function (l: Level).marshal_json() -> ([byte], Error) {
    return (strconv::append_quote(nil, l.string()), nil)
}

// UnmarshalJSON implements [encoding/json.Unmarshaler]
// It accepts any string produced by [Level.MarshalJSON],
// ignoring case.
// It also accepts numeric offsets that would result in a different string on
// output. For example, "Error-8" would marshal as "INFO".
export function (l: &Level).unmarshal_json(data: [byte]) -> Error {
    let (s, err) = strconv::unquote((data as string))
    if err != nil {
        return err
    }
    return l.parse(s)
}

// MarshalText implements [encoding.TextMarshaler]
// by calling [Level.String].
export function (l: Level).marshal_text() -> ([byte], Error) {
    return ((l.string() as [byte]), nil)
}

// UnmarshalText implements [encoding.TextUnmarshaler].
// It accepts any string produced by [Level.MarshalText],
// ignoring case.
// It also accepts numeric offsets that would result in a different string on
// output. For example, "Error-8" would marshal as "INFO".
export function (l: &Level).unmarshal_text(data: [byte]) -> Error {
    return l.parse((data as string))
}

function (l: &Level).parse(s: string) -> Error {
    let mutable err: Error = nil
    function() {
        defer function() {
            if err != nil {
                err = fmt::errorf("slog: level string %q: %w", s, err)
            }
        }()
        let mutable name = s
        let mutable offset = 0
        {
            let i = strings::index_any(s, "+-")
            if i >= 0 {
                name = s[..<i]
                (offset, err) = strconv::atoi(s[i..])
                if err != nil {
                    err = err
                    return
                }
            }
        }
        when strings::to_upper(name) is {
            "DEBUG" => {
                *l = LEVEL_DEBUG
            }
            "INFO" => {
                *l = LEVEL_INFO
            }
            "WARN" => {
                *l = LEVEL_WARN
            }
            "ERROR" => {
                *l = LEVEL_ERROR
            }
            _ => {
                err = errors::new("unknown name")
                return
            }
        }
        *l += (offset as Level)
        err = nil
        return
    }()
    return err
}

// Level returns the receiver.
// It implements Leveler.
export function (l: Level).level() -> Level {
    return l
}

// A LevelVar is a Level variable, to allow a Handler level to change
// dynamically.
// It implements Leveler as well as a Set method,
// and it is safe for use by multiple goroutines.
// The zero LevelVar corresponds to LevelInfo.
export struct LevelVar {
    val: atomic::Int64,
}

// Level returns v's level.
export function (v: &LevelVar).level() -> Level {
    return ((v.val.load() as integer) as Level)
}

// Set sets v's level to l.
export function (v: &LevelVar).set(l: Level) {
    v.val.store((l as int64))
}

export function (v: &LevelVar).string() -> string {
    return fmt::sprintf("LevelVar(%s)", v.level())
}

// MarshalText implements [encoding.TextMarshaler]
// by calling [Level.MarshalText].
export function (v: &LevelVar).marshal_text() -> ([byte], Error) {
    return v.level().marshal_text()
}

// UnmarshalText implements [encoding.TextUnmarshaler]
// by calling [Level.UnmarshalText].
export function (v: &LevelVar).unmarshal_text(data: [byte]) -> Error {
    let l: Level = 0
    {
        let err = l.unmarshal_text(data)
        if err != nil {
            return err
        }
    }
    v.set(l)
    return nil
}

// A Leveler provides a Level value.
//
// As Level itself implements Leveler, clients typically supply
// a Level value wherever a Leveler is needed, such as in HandlerOptions.
// Clients who need to vary the level dynamically can provide a more complex
// Leveler implementation such as *LevelVar.
export interface Leveler {
    function level() -> Level
}

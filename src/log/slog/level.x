// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/level.go
module slog

import errors
import fmt
import strconv
import strings
import sync.atomic

// A Level is the importance or severity of a log event.
// The higher the level, the more important or severe the event.
export type Level = integer

export const LEVEL_DEBUG: Level = -4

export const LEVEL_INFO: Level = 0

export const LEVEL_WARN: Level = 4

export const LEVEL_ERROR: Level = 8

// Level.string returns a name for the level.
// If the level has a name, then that name
// in uppercase is returned.
// If the level is between named values, then
// an integer is appended to the uppercased name.
// Examples:
// LevelWarn.String() => "WARN"
// (LevelInfo+2).String() => "INFO+2"
export function (l: Level).string() -> string {
    let str = function(base: string, val: Level) -> string {
        if val == 0 {
            return base
        }
        let mutable sval = strconv::itoa(val as integer)
        if val > 0 {
            sval = "+" + sval
        }
        return base + sval
    }
    when {
        l < LEVEL_INFO => {
            return str("DEBUG", l - LEVEL_DEBUG)
        }
        l < LEVEL_WARN => {
            return str("INFO", l - LEVEL_INFO)
        }
        l < LEVEL_ERROR => {
            return str("WARN", l - LEVEL_WARN)
        }
        _ => {
            return str("ERROR", l - LEVEL_ERROR)
        }
    }
}

// Level.marshal_json implements [encoding/json.Marshaler]
// by quoting the output of `Level.string`.
export function (l: Level).marshal_json() -> ([byte], Error) {
    return (strconv::append_quote(nil, l.string()), nil)
}

// Level.unmarshal_json implements [encoding/json.Unmarshaler]
// It accepts any string produced by `Level.marshal_json`,
// ignoring case.
// It also accepts numeric offsets that would result in a different string on
// output. For example, "Error-8" would marshal as "INFO".
export function (mutable l: &Level).unmarshal_json(data: [byte]) -> Error {
    let (s, err) = strconv::unquote(data as string)
    if err != nil {
        return err
    }
    return l.parse(s)
}

// Level.append_text implements `encoding::TextAppender`
// by calling `Level.string`.
export function (l: Level).append_text(b: [byte]) -> ([byte], Error) {
    return (b.extend(l.string()), nil)
}

// Level.marshal_text implements `encoding::TextMarshaler`
// by calling `Level.append_text`.
export function (l: Level).marshal_text() -> ([byte], Error) {
    return l.append_text(nil)
}

// Level.unmarshal_text implements `encoding::TextUnmarshaler`.
// It accepts any string produced by `Level.marshal_text`,
// ignoring case.
// It also accepts numeric offsets that would result in a different string on
// output. For example, "Error-8" would marshal as "INFO".
export function (mutable l: &Level).unmarshal_text(data: [byte]) -> Error {
    return l.parse(data as string)
}

function (mutable l: &Level).parse(s: string) -> Error {
    let mutable err: Error = nil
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
                return err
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
            return errors::new("unknown name")
        }
    }
    *l += offset as Level
    return nil
}

// Level.level returns the receiver.
// It implements `Leveler`.
export function (l: Level).level() -> Level {
    return l
}

// A LevelVar is a `Level` variable, to allow a `Handler` level to change
// dynamically.
// It implements `Leveler` as well as a Set method,
// and it is safe for use by multiple tasks.
// The zero LevelVar corresponds to `LEVEL_INFO`.
export struct LevelVar {
    val: atomic::Int64,
}

// LevelVar.level returns v's level.
export function (mutable v: &LevelVar).level() -> Level {
    return v.val.load() as integer as Level
}

// LevelVar.set sets v's level to l.
export function (mutable v: &LevelVar).set(l: Level) {
    v.val.store(l as int64)
}

export function (mutable v: &LevelVar).string() -> string {
    return fmt::sprintf("LevelVar(%s)", v.level())
}

// LevelVar.append_text implements `encoding::TextAppender`
// by calling `Level.append_text`.
export function (mutable v: &LevelVar).append_text(b: [byte]) -> ([byte], Error) {
    return v.level().append_text(b)
}

// LevelVar.marshal_text implements `encoding::TextMarshaler`
// by calling `LevelVar.append_text`.
export function (mutable v: &LevelVar).marshal_text() -> ([byte], Error) {
    return v.append_text(nil)
}

// LevelVar.unmarshal_text implements `encoding::TextUnmarshaler`
// by calling `Level.unmarshal_text`.
export function (mutable v: &LevelVar).unmarshal_text(data: [byte]) -> Error {
    let mutable l: Level = 0
    {
        let err = l.unmarshal_text(data)
        if err != nil {
            return err
        }
    }
    v.set(l)
    return nil
}

// A Leveler provides a `Level` value.
// As Level itself implements Leveler, clients typically supply
// a Level value wherever a Leveler is needed, such as in `HandlerOptions`.
// Clients who need to vary the level dynamically can provide a more complex
// Leveler implementation such as *`LevelVar`.
export interface Leveler {
    function level() -> Level
}

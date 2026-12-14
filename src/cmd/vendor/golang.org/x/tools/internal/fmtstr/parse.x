// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package fmtstr defines a parser for format strings as used by [fmt.Printf].

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/fmtstr/parse.go
module fmtstr

import fmt
import strconv
import strings
import unicode.utf8

// Operation holds the parsed representation of a printf operation such as "%3.*[4]d".
// It is constructed by `parse`.
export struct Operation {
    export text: string,
    export verb: Verb,
    export range: Range,
    export flags: string,
    export width: Size,
    export prec: Size,
}

// Size describes an optional width or precision in a format operation.
// It may represent no value, a literal number, an asterisk, or an indexed asterisk.
export struct Size {
    export fixed: integer,
    export dynamic: integer,
    export index: integer,
    export range: Range,
}

// Verb represents the verb character of a format operation (e.g., 'd', 's', 'f').
// It also includes positional information and any explicit argument indexing.
export struct Verb {
    export verb: character,
    export range: Range,
    export index: integer,
    export arg_index: integer,
}

// byte offsets of format string
export struct Range {
    export start: integer,
    export end: integer,
}

// parse takes a format string and its index in the printf-like call,
// parses out all format operations, returns a slice of parsed
// `Operation` which describes flags, width, precision, verb, and argument indexing,
// or an error if parsing fails.
// All error messages are in predicate form ("call has a problem")
// so that they may be affixed into a subject ("log.Printf ").
// The flags will only be a subset of ['#', '0', '+', '-', ' '].
// It does not perform any validation of verbs, nor the
// existence of corresponding arguments (obviously it can't). The provided format string may differ
// from the one in CallExpr, such as a concatenated string or a string
// referred to by the argument in the CallExpr.
export function parse(format: string, idx: integer) -> ([&Operation], Error) {
    if not strings::contains(format, "%") {
        return (nil, fmt::errorf("call has arguments but no formatting directives"))
    }
    let first_arg = idx + 1
    let mutable arg_num = first_arg
    let mutable operations: [&Operation] = nil
    {
        let mutable i = 0
        let mutable w = 0
        while i < format.length() {
            w = 1
            if format[i] != '%' {
                i += w
                continue
            }
            let (mutable state, err) = parse_operation(format[i..], first_arg, arg_num)
            if err != nil {
                return (nil, err)
            }
            state.operation.add_offset(i)
            operations = operations.appending(state.operation)
            w = state.operation.text.length()
            if state.operation.verb.verb != '%' {
                arg_num = state.arg_num + 1
            }
            i += w
        }
    }
    return (operations, nil)
}

// Internal parsing state to operation.
struct State {
    operation: &Operation,
    first_arg: integer,
    arg_num: integer,
    has_index: boolean,
    index: integer,
    index_pos: integer,
    index_pending: boolean,
    nbytes: integer,
}

// parse_operation parses one format operation starting at the given substring `format`,
// which should begin with '%'. It returns a fully populated state or an error
// if the operation is malformed. The firstArg and argNum parameters help determine how
// arguments map to this operation.
// Parse sequence: '%' -> flags -> {[N]* or width} -> .{[N]* or precision} -> [N] -> verb.
function parse_operation(format: string, first_arg: integer, arg_num: integer) -> (&State, Error) {
    let mutable state = &State {
        operation: &Operation { text: format, width: Size { fixed: -1, dynamic: -1, index: -1 }, prec: Size { fixed: -1, dynamic: -1, index: -1 } },
        first_arg: first_arg,
        arg_num: arg_num,
        has_index: false,
        index: 0,
        index_pos: 0,
        index_pending: false,
        nbytes: "%".length(),
    }
    state.parse_flags()
    {
        let err = state.parse_index()
        if err != nil {
            return (nil, err)
        }
    }
    state.parse_size(WIDTH)
    {
        let err = state.parse_precision()
        if err != nil {
            return (nil, err)
        }
    }
    if not state.index_pending {
        {
            let err = state.parse_index()
            if err != nil {
                return (nil, err)
            }
        }
    }
    if state.nbytes == state.operation.text.length() {
        return (nil, fmt::errorf("format %s is missing verb at end of string", state.operation.text))
    }
    let (verb, w) = utf8::decode_rune_in_string(state.operation.text[state.nbytes..])
    if state.index_pending {
        state.operation.verb = Verb {
            verb: verb,
            range: Range { start: state.index_pos, end: state.nbytes + w },
            index: state.index,
            arg_index: state.arg_num,
        }
    } else {
        state.operation.verb = Verb { verb: verb, range: Range { start: state.nbytes, end: state.nbytes + w }, index: -1, arg_index: state.arg_num }
    }
    state.nbytes += w
    state.operation.text = state.operation.text[..<state.nbytes]
    return (state, nil)
}

// Operation.add_offset adjusts the recorded positions in Verb, Width, Prec, and the
// operation's overall Range to be relative to the position in the full format string.
function (mutable s: &Operation).add_offset(parsed_len: integer) {
    s.verb.range.start += parsed_len
    s.verb.range.end += parsed_len
    s.range.start = parsed_len
    s.range.end = s.verb.range.end
    if s.prec.fixed != -1 or s.prec.dynamic != -1 {
        s.prec.range.start += parsed_len
        s.prec.range.end += parsed_len
    }
    if s.width.fixed != -1 or s.width.dynamic != -1 {
        s.width.range.start += parsed_len
        s.width.range.end += parsed_len
    }
}

// State.parse_flags accepts any printf flags.
function (mutable s: &State).parse_flags() {
    s.operation.flags = prefix_of(s.operation.text[s.nbytes..], "#0+- ")
    s.nbytes += s.operation.flags.length()
}

// prefix_of returns the prefix of s composed only of characters from the specified set.
function prefix_of(s: string, set: string) -> string {
    let rest = strings::trim_left(s, set)
    return s[..<s.length() - rest.length()]
}

// State.parse_index parses an argument index of the form "[n]" that can appear
// in a printf operation (e.g., "%[2]d"). Returns an error if syntax is
// malformed or index is invalid.
function (mutable s: &State).parse_index() -> Error {
    if s.nbytes == s.operation.text.length() or s.operation.text[s.nbytes] != '[' {
        return nil
    }
    s.nbytes += 1
    let start = s.nbytes
    {
        let (num, ok) = s.scan_num()
        if ok {
            s.index = num
            s.index_pos = start - 1
        }
    }
    let mutable ok = true
    if s.nbytes == s.operation.text.length() or s.nbytes == start or s.operation.text[s.nbytes] != ']' {
        ok = false
        s.nbytes = strings::index(s.operation.text[start..], "]")
        if s.nbytes < 0 {
            return fmt::errorf("format %s is missing closing ]", s.operation.text)
        }
        s.nbytes = s.nbytes + start
    }
    let (arg32, err) = strconv::parse_int(s.operation.text[start..<s.nbytes], 10, 32)
    if err != nil or not ok or arg32 <= 0 {
        return fmt::errorf("format has invalid argument index [%s]", s.operation.text[start..<s.nbytes])
    }
    s.nbytes += 1
    let mutable arg = arg32 as integer
    arg += s.first_arg - 1
    s.arg_num = arg
    s.has_index = true
    s.index_pending = true
    return nil
}

// State.scan_num advances through a decimal number if present, which represents a `Size` or [Index].
function (mutable s: &State).scan_num() -> (integer, boolean) {
    let start = s.nbytes
    while s.nbytes < s.operation.text.length() {
        let c = s.operation.text[s.nbytes]
        if c < '0' or '9' < c {
            if start < s.nbytes {
                let (num, _) = strconv::parse_int(s.operation.text[start..<s.nbytes], 10, 32)
                return (num as integer, true)
            } else {
                return (0, false)
            }
        }
        s.nbytes += 1
    }
    return (0, false)
}

type SizeType = integer

export const WIDTH: SizeType = 0

export const PRECISION: SizeType = 1

// State.parse_size parses a width or precision specifier. It handles literal numeric
// values (e.g., "%3d"), asterisk values (e.g., "%*d"), or indexed asterisk values (e.g., "%[2]*d").
function (mutable s: &State).parse_size(kind: SizeType) {
    if s.nbytes < s.operation.text.length() and s.operation.text[s.nbytes] == '*' {
        s.nbytes += 1
        if s.index_pending {
            s.index_pending = false
            let mutable size = Size { fixed: -1, dynamic: s.arg_num, index: s.index, range: Range { start: s.index_pos, end: s.nbytes } }
            when kind is {
                WIDTH => {
                    s.operation.width = size
                }
                PRECISION => {
                    size.range.start -= ".".length()
                    s.operation.prec = size
                }
                _ => {
                    panic(kind)
                }
            }
        } else {
            let mutable size = Size { dynamic: s.arg_num, index: -1, fixed: -1, range: Range { start: s.nbytes - 1, end: s.nbytes } }
            when kind is {
                WIDTH => {
                    s.operation.width = size
                }
                PRECISION => {
                    size.range.start -= 1
                    s.operation.prec = size
                }
                _ => {
                    panic(kind)
                }
            }
        }
        s.arg_num += 1
    } else {
        let start = s.nbytes
        {
            let (num, ok) = s.scan_num()
            if ok {
                let mutable size = Size { fixed: num, index: -1, dynamic: -1, range: Range { start: start, end: s.nbytes } }
                when kind is {
                    WIDTH => {
                        s.operation.width = size
                    }
                    PRECISION => {
                        size.range.start -= 1
                        s.operation.prec = size
                    }
                    _ => {
                        panic(kind)
                    }
                }
            }
        }
    }
}

// State.parse_precision checks if there's a precision specified after a '.' character.
// If found, it may also parse an index or an asterisk. Returns an error if any index
// parsing fails.
function (mutable s: &State).parse_precision() -> Error {
    if s.nbytes < s.operation.text.length() and s.operation.text[s.nbytes] == '.' {
        s.nbytes += 1
        {
            let err = s.parse_index()
            if err != nil {
                return err
            }
        }
        s.parse_size(PRECISION)
    }
    return nil
}

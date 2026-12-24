// X standard library compatibility layer: Zig format parser helpers (module zigfmtapi)
//
// Cursor helpers for format-string parsing: peeking, literal matching, digit
// runs, brace specifiers and argument-state tracking.

module zigfmtapi

import errors

function zigfmtapi_arg_has_unused(used: [boolean]) -> boolean {
    let mutable i = 0
    while i < used.length() {
        if not used[i] then { return true }
        i = i + 1
    }
    return false
}

function zigfmtapi_arg_next(index: integer, count: integer) -> Option<integer> {
    if index < 0 or index >= count then { return Option.none }
    return Option.some(value: index)
}

function zigfmtapi_parser_peek(text: string, index: integer) -> Option<character> {
    if index < 0 or index >= text.length() then { return Option.none }
    return Option.some(value: text[index])
}

function zigfmtapi_parser_maybe(text: string, index: integer, expected: string) -> Option<integer> {
    if index < 0 or index + expected.length() > text.length() then { return Option.none }
    let mutable i = 0
    while i < expected.length() {
        if text[index + i] != expected[i] then { return Option.none }
        i = i + 1
    }
    return Option.some(value: index + expected.length())
}

function zigfmtapi_parser_number(text: string, index: integer) -> Result<(integer, integer), Error> {
    if index < 0 or index >= text.length() then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "expected number"))
    }
    let mutable i = index
    let mutable value = 0
    let mutable digits = 0
    while i < text.length() {
        let code = text[i] as integer
        if code < 48 or code > 57 then { break }
        value = value * 10 + (code - 48)
        digits = digits + 1
        i = i + 1
    }
    if digits == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "expected number"))
    }
    return Result.ok(value: (value, i))
}

function zigfmtapi_char_in(ch: character, set: string) -> boolean {
    let mutable i = 0
    while i < set.length() {
        if set[i] == ch then { return true }
        i = i + 1
    }
    return false
}

function zigfmtapi_parser_until(text: string, index: integer, stop: string) -> (string, integer) {
    let length = text.length()
    if index < 0 then { return ("", 0) }
    if index > length then { return ("", length) }
    let mutable i = index
    while i < length {
        if zigfmtapi_char_in(text[i], stop) then {
            return (text[from index until i], i)
        }
        i = i + 1
    }
    return (text[from index until length], length)
}

function zigfmtapi_parser_specifier(text: string, index: integer) -> Result<(string, integer), Error> {
    if index < 0 or index >= text.length() then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "expected specifier"))
    }
    if (text[index] as integer) != 123 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "expected opening brace"))
    }
    let mutable i = index + 1
    while i < text.length() and (text[i] as integer) != 125 {
        i = i + 1
    }
    if i >= text.length() then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "unterminated specifier"))
    }
    return Result.ok(value: (text[from index + 1 until i], i + 1))
}

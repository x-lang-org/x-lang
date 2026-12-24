// X standard library: strict, Result-returning text parsing (module parse)

module parse

import errors
import limits
import strings
import floattext

function parse_integer(text: string, base: integer = 10, allow_whitespace: boolean = false) -> Result<integer, Error> {
    if base != 0 and (base < 2 or base > 36) then {
        _runtime_fail("parse.integer: base must be 0 or between 2 and 36")
    }
    let mutable source = text
    if allow_whitespace then {
        source = strings_trim(text)
    }
    let length = source.length()
    if length == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "parse.integer: empty input"))
    }
    let mutable pos = 0
    let mutable negative = false
    let first = source[0]
    if first == '+' then {
        pos = 1
    } else if first == '-' then {
        negative = true
        pos = 1
    }
    let mutable radix = base
    let mutable prefix_length = 0
    if base == 0 then {
        radix = 10
        if pos + 1 < length and source[pos] == '0' then {
            let marker = source[pos + 1]
            if marker == 'x' or marker == 'X' then {
                radix = 16
                prefix_length = 2
            } else if marker == 'o' or marker == 'O' then {
                radix = 8
                prefix_length = 2
            } else if marker == 'b' or marker == 'B' then {
                radix = 2
                prefix_length = 2
            }
        }
        pos += prefix_length
    }
    if pos >= length then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "parse.integer: no digits"))
    }
    let mutable acc = 0
    let mutable digits = 0
    while pos < length {
        let ch = source[pos]
        let code = ch as integer
        let mutable digit = -1
        if code >= 48 and code <= 57 then {
            digit = code - 48
        } else if code >= 97 and code <= 122 then {
            digit = code - 97 + 10
        } else if code >= 65 and code <= 90 then {
            digit = code - 65 + 10
        }
        if digit < 0 or digit >= radix then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "parse.integer: invalid digit"))
        }
        if acc < (limits.INTEGER_MIN + digit) / radix then {
            return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "parse.integer: integer out of range"))
        }
        acc = acc * radix - digit
        digits += 1
        pos += 1
    }
    if digits == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "parse.integer: no digits"))
    }
    if negative then {
        return Result.ok(value: acc)
    }
    if acc == limits.INTEGER_MIN then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "parse.integer: integer out of range"))
    }
    return Result.ok(value: -acc)
}

function parse_float(text: string, allow_whitespace: boolean = false) -> Result<float, Error> {
    let mutable source = text
    if allow_whitespace then {
        source = strings_trim(text)
    }
    let (status, value) = floattext.parse(source)
    if status == 0 then {
        return Result.ok(value: value as float)
    }
    if status == 2 then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "parse.float: number out of range"))
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "parse.float: invalid number"))
}

function parse_boolean(text: string) -> Result<boolean, Error> {
    if text == "true" then {
        return Result.ok(value: true)
    }
    if text == "false" then {
        return Result.ok(value: false)
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "parse.boolean: expected true or false"))
}

function parse_character(text: string) -> Result<character, Error> {
    if text.length() != 1 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "parse.character: expected exactly one character"))
    }
    return Result.ok(value: text[0])
}

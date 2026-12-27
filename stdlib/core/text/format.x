// X standard library: locale-independent numeric formatting (module format)

module format

import strings
import floattext
import errors

function format_integer(value: integer, base: integer = 10) -> string {
    if base < 2 or base > 36 then {
        errors.panic("format.integer: base must be between 2 and 36")
    }
    if value == 0 then {
        return "0"
    }
    let alphabet = "0123456789abcdefghijklmnopqrstuvwxyz"
    let negative = value < 0
    let mutable v = value
    let mutable digits: [character] = []
    while v != 0 {
        let remainder = v % base
        let mutable digit = remainder
        if digit < 0 then {
            digit = -digit
        }
        digits.push(alphabet[digit])
        v = v / base
    }
    let mutable out = new_string_builder()
    if negative then {
        out.append_char('-')
    }
    let mutable i = digits.length() - 1
    while i >= 0 {
        out.append_char(digits[i])
        i -= 1
    }
    return out.to_string()
}

function format_fixed<T>(value: T, digits: integer) -> string {
    if digits < 0 or digits > 1000 then {
        errors.panic("format.fixed: digit count must be between 0 and 1000")
    }
    return floattext.fixed(value, digits)
}

function format_scientific<T>(value: T, digits: integer) -> string {
    if digits < 0 or digits > 1000 then {
        errors.panic("format.scientific: digit count must be between 0 and 1000")
    }
    return floattext.scientific(value, digits)
}

function format_padded_integer(value: integer, width: integer, pad: string = "0", base: integer = 10) -> string {
    return strings_pad_left(format_integer(value, base), width, pad)
}

// Formats a boolean as "true" or "false".
function format_boolean(value: boolean) -> string {
    if value then {
        return "true"
    }
    return "false"
}

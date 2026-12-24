// X standard library: ASCII character values and helpers (module ascii_char)
//
// Rust's core::ascii::Char is an enum of the 128 ASCII code points.  X has no
// dedicated ASCII enum, so this module represents an ASCII character as an
// integer in 0..127 and names every code point with an ASCII_CHAR_* constant.
// The helpers validate ranges and implement digit/escaping/case-folding rules
// that operate on ASCII only.

module ascii_char

import errors
import hex
import strings
import unicode

alias AsciiChar = integer

constant ASCII_CHAR_MIN = 0
constant ASCII_CHAR_MAX = 127
constant ASCII_CHAR_NULL = 0
constant ASCII_CHAR_STARTOFHEADING = 1
constant ASCII_CHAR_STARTOFTEXT = 2
constant ASCII_CHAR_ENDOFTEXT = 3
constant ASCII_CHAR_ENDOFTRANSMISSION = 4
constant ASCII_CHAR_ENQUIRY = 5
constant ASCII_CHAR_ACKNOWLEDGE = 6
constant ASCII_CHAR_BELL = 7
constant ASCII_CHAR_BACKSPACE = 8
constant ASCII_CHAR_CHARACTERTABULATION = 9
constant ASCII_CHAR_LINEFEED = 10
constant ASCII_CHAR_LINETABULATION = 11
constant ASCII_CHAR_FORMFEED = 12
constant ASCII_CHAR_CARRIAGERETURN = 13
constant ASCII_CHAR_SHIFTOUT = 14
constant ASCII_CHAR_SHIFTIN = 15
constant ASCII_CHAR_DATALINKESCAPE = 16
constant ASCII_CHAR_DEVICECONTROLONE = 17
constant ASCII_CHAR_DEVICECONTROLTWO = 18
constant ASCII_CHAR_DEVICECONTROLTHREE = 19
constant ASCII_CHAR_DEVICECONTROLFOUR = 20
constant ASCII_CHAR_NEGATIVEACKNOWLEDGE = 21
constant ASCII_CHAR_SYNCHRONOUSIDLE = 22
constant ASCII_CHAR_ENDOFTRANSMISSIONBLOCK = 23
constant ASCII_CHAR_CANCEL = 24
constant ASCII_CHAR_ENDOFMEDIUM = 25
constant ASCII_CHAR_SUBSTITUTE = 26
constant ASCII_CHAR_ESCAPE = 27
constant ASCII_CHAR_INFORMATIONSEPARATORFOUR = 28
constant ASCII_CHAR_INFORMATIONSEPARATORTHREE = 29
constant ASCII_CHAR_INFORMATIONSEPARATORTWO = 30
constant ASCII_CHAR_INFORMATIONSEPARATORONE = 31
constant ASCII_CHAR_SPACE = 32
constant ASCII_CHAR_EXCLAMATIONMARK = 33
constant ASCII_CHAR_QUOTATIONMARK = 34
constant ASCII_CHAR_NUMBERSIGN = 35
constant ASCII_CHAR_DOLLARSIGN = 36
constant ASCII_CHAR_PERCENTSIGN = 37
constant ASCII_CHAR_AMPERSAND = 38
constant ASCII_CHAR_APOSTROPHE = 39
constant ASCII_CHAR_LEFTPARENTHESIS = 40
constant ASCII_CHAR_RIGHTPARENTHESIS = 41
constant ASCII_CHAR_ASTERISK = 42
constant ASCII_CHAR_PLUSSIGN = 43
constant ASCII_CHAR_COMMA = 44
constant ASCII_CHAR_HYPHENMINUS = 45
constant ASCII_CHAR_FULLSTOP = 46
constant ASCII_CHAR_SOLIDUS = 47
constant ASCII_CHAR_DIGIT0 = 48
constant ASCII_CHAR_DIGIT1 = 49
constant ASCII_CHAR_DIGIT2 = 50
constant ASCII_CHAR_DIGIT3 = 51
constant ASCII_CHAR_DIGIT4 = 52
constant ASCII_CHAR_DIGIT5 = 53
constant ASCII_CHAR_DIGIT6 = 54
constant ASCII_CHAR_DIGIT7 = 55
constant ASCII_CHAR_DIGIT8 = 56
constant ASCII_CHAR_DIGIT9 = 57
constant ASCII_CHAR_COLON = 58
constant ASCII_CHAR_SEMICOLON = 59
constant ASCII_CHAR_LESSTHANSIGN = 60
constant ASCII_CHAR_EQUALSSIGN = 61
constant ASCII_CHAR_GREATERTHANSIGN = 62
constant ASCII_CHAR_QUESTIONMARK = 63
constant ASCII_CHAR_COMMERCIALAT = 64
constant ASCII_CHAR_CAPITALA = 65
constant ASCII_CHAR_CAPITALB = 66
constant ASCII_CHAR_CAPITALC = 67
constant ASCII_CHAR_CAPITALD = 68
constant ASCII_CHAR_CAPITALE = 69
constant ASCII_CHAR_CAPITALF = 70
constant ASCII_CHAR_CAPITALG = 71
constant ASCII_CHAR_CAPITALH = 72
constant ASCII_CHAR_CAPITALI = 73
constant ASCII_CHAR_CAPITALJ = 74
constant ASCII_CHAR_CAPITALK = 75
constant ASCII_CHAR_CAPITALL = 76
constant ASCII_CHAR_CAPITALM = 77
constant ASCII_CHAR_CAPITALN = 78
constant ASCII_CHAR_CAPITALO = 79
constant ASCII_CHAR_CAPITALP = 80
constant ASCII_CHAR_CAPITALQ = 81
constant ASCII_CHAR_CAPITALR = 82
constant ASCII_CHAR_CAPITALS = 83
constant ASCII_CHAR_CAPITALT = 84
constant ASCII_CHAR_CAPITALU = 85
constant ASCII_CHAR_CAPITALV = 86
constant ASCII_CHAR_CAPITALW = 87
constant ASCII_CHAR_CAPITALX = 88
constant ASCII_CHAR_CAPITALY = 89
constant ASCII_CHAR_CAPITALZ = 90
constant ASCII_CHAR_LEFTSQUAREBRACKET = 91
constant ASCII_CHAR_REVERSESOLIDUS = 92
constant ASCII_CHAR_RIGHTSQUAREBRACKET = 93
constant ASCII_CHAR_CIRCUMFLEXACCENT = 94
constant ASCII_CHAR_LOWLINE = 95
constant ASCII_CHAR_GRAVEACCENT = 96
constant ASCII_CHAR_SMALLA = 97
constant ASCII_CHAR_SMALLB = 98
constant ASCII_CHAR_SMALLC = 99
constant ASCII_CHAR_SMALLD = 100
constant ASCII_CHAR_SMALLE = 101
constant ASCII_CHAR_SMALLF = 102
constant ASCII_CHAR_SMALLG = 103
constant ASCII_CHAR_SMALLH = 104
constant ASCII_CHAR_SMALLI = 105
constant ASCII_CHAR_SMALLJ = 106
constant ASCII_CHAR_SMALLK = 107
constant ASCII_CHAR_SMALLL = 108
constant ASCII_CHAR_SMALLM = 109
constant ASCII_CHAR_SMALLN = 110
constant ASCII_CHAR_SMALLO = 111
constant ASCII_CHAR_SMALLP = 112
constant ASCII_CHAR_SMALLQ = 113
constant ASCII_CHAR_SMALLR = 114
constant ASCII_CHAR_SMALLS = 115
constant ASCII_CHAR_SMALLT = 116
constant ASCII_CHAR_SMALLU = 117
constant ASCII_CHAR_SMALLV = 118
constant ASCII_CHAR_SMALLW = 119
constant ASCII_CHAR_SMALLX = 120
constant ASCII_CHAR_SMALLY = 121
constant ASCII_CHAR_SMALLZ = 122
constant ASCII_CHAR_LEFTCURLYBRACKET = 123
constant ASCII_CHAR_VERTICALLINE = 124
constant ASCII_CHAR_RIGHTCURLYBRACKET = 125
constant ASCII_CHAR_TILDE = 126
constant ASCII_CHAR_DELETE = 127

function ascii_char_from_u8(value: integer) -> Option<integer> {
    if value >= 0 and value <= 127 then {
        return Option.some(value: value)
    }
    return Option.none
}

function ascii_char_from_u8_unchecked(value: integer) -> integer {
    return value
}

function ascii_char_to_u8(value: integer) -> integer {
    return value
}

function ascii_char_to_char(value: integer) -> character {
    if value < 0 or value > 127 then {
        _runtime_fail("ascii_char.to_char: value out of ASCII range")
    }
    return value as character
}

function ascii_char_to_lower(value: integer) -> integer {
    if value >= 65 and value <= 90 then {
        return value + 32
    }
    return value
}

function ascii_char_to_upper(value: integer) -> integer {
    if value >= 97 and value <= 122 then {
        return value - 32
    }
    return value
}

function ascii_char_eq_ignore_case(left: integer, right: integer) -> boolean {
    return ascii_char_to_lower(left) == ascii_char_to_lower(right)
}

function ascii_char_is_digit(value: integer) -> boolean {
    return value >= 48 and value <= 57
}

function ascii_char_is_ascii(value: integer) -> boolean {
    return value >= 0 and value <= 127
}

function ascii_char_is_control(value: integer) -> boolean {
    return value >= 0 and value < 32 or value == 127
}

function ascii_char_is_whitespace(value: integer) -> boolean {
    return value == 32 or value == 9 or value == 10 or value == 12 or value == 13
}

function ascii_char_digit_value(value: integer) -> integer {
    if value >= 48 and value <= 57 then {
        return value - 48
    }
    if value >= 97 and value <= 102 then {
        return value - 97 + 10
    }
    if value >= 65 and value <= 70 then {
        return value - 65 + 10
    }
    return -1
}

function ascii_char_digit(value: integer) -> Option<integer> {
    let digit = ascii_char_digit_value(value)
    if digit < 0 then {
        return Option.none
    }
    return Option.some(value: digit)
}

function ascii_char_digit_unchecked(value: integer) -> integer {
    let digit = ascii_char_digit_value(value)
    if digit < 0 then {
        _runtime_fail("ascii_char.digit_unchecked: not an ASCII digit")
    }
    return digit
}

function ascii_char_hex_digit(value: integer) -> string {
    let alphabet = "0123456789abcdef"
    return alphabet[value] as string
}

function ascii_char_escape_ascii(value: integer) -> string {
    if value < 0 or value > 127 then {
        _runtime_fail("ascii_char.escape_ascii: value out of ASCII range")
    }
    if value == 9 then { return "\\t" }
    if value == 13 then { return "\\r" }
    if value == 10 then { return "\\n" }
    if value == 92 then { return "\\\\" }
    if value == 39 then { return "\\'" }
    if value == 34 then { return "\\\"" }
    if value >= 32 and value <= 126 then {
        return (value as character) as string
    }
    return "\\x" + ascii_char_hex_digit(value / 16) + ascii_char_hex_digit(value % 16)
}

function ascii_char_escape_default(value: integer) -> string {
    return ascii_char_escape_ascii(value)
}

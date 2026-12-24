// X standard library: HTML escaping helpers (module htmlescape)
//
// Pairs with the html module: EscapeString escapes the five HTML special
// characters, UnescapeString decodes named and numeric character references
// (semicolon-terminated entities plus the common legacy entities without
// semicolons), and helper predicates classify special characters.

module htmlescape

import errors
import parse
import strings

function htmlescape_escape_string(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        if ch == '&' then {
            out.append("&amp;")
        } else if ch == '\'' then {
            out.append("&#39;")
        } else if ch == '<' then {
            out.append("&lt;")
        } else if ch == '>' then {
            out.append("&gt;")
        } else if ch == '"' then {
            out.append("&#34;")
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

function htmlescape_named_entity(name: string) -> Option<string> {
    // A subset of HTML5 named references covering the common entities.
    if name == "amp" or name == "AMP" then { return Option.some(value: "&") }
    if name == "lt" or name == "LT" then { return Option.some(value: "<") }
    if name == "gt" or name == "GT" then { return Option.some(value: ">") }
    if name == "quot" or name == "QUOT" then { return Option.some(value: "\"") }
    if name == "apos" then { return Option.some(value: "'") }
    if name == "nbsp" then { return Option.some(value: "\u00A0") }
    if name == "copy" or name == "COPY" then { return Option.some(value: "\u00A9") }
    if name == "reg" or name == "REG" then { return Option.some(value: "\u00AE") }
    if name == "trade" then { return Option.some(value: "\u2122") }
    if name == "mdash" then { return Option.some(value: "\u2014") }
    if name == "ndash" then { return Option.some(value: "\u2013") }
    if name == "hellip" then { return Option.some(value: "\u2026") }
    if name == "laquo" then { return Option.some(value: "\u00AB") }
    if name == "raquo" then { return Option.some(value: "\u00BB") }
    if name == "lsquo" then { return Option.some(value: "\u2018") }
    if name == "rsquo" then { return Option.some(value: "\u2019") }
    if name == "ldquo" then { return Option.some(value: "\u201C") }
    if name == "rdquo" then { return Option.some(value: "\u201D") }
    if name == "euro" then { return Option.some(value: "\u20AC") }
    if name == "pound" then { return Option.some(value: "\u00A3") }
    if name == "yen" then { return Option.some(value: "\u00A5") }
    if name == "cent" then { return Option.some(value: "\u00A2") }
    if name == "sect" then { return Option.some(value: "\u00A7") }
    if name == "para" then { return Option.some(value: "\u00B6") }
    if name == "middot" then { return Option.some(value: "\u00B7") }
    if name == "bull" then { return Option.some(value: "\u2022") }
    if name == "times" then { return Option.some(value: "\u00D7") }
    if name == "divide" then { return Option.some(value: "\u00F7") }
    if name == "plusmn" then { return Option.some(value: "\u00B1") }
    if name == "deg" then { return Option.some(value: "\u00B0") }
    if name == "frac12" then { return Option.some(value: "\u00BD") }
    if name == "frac14" then { return Option.some(value: "\u00BC") }
    if name == "frac34" then { return Option.some(value: "\u00BE") }
    if name == "sup2" then { return Option.some(value: "\u00B2") }
    if name == "sup3" then { return Option.some(value: "\u00B3") }
    if name == "micro" then { return Option.some(value: "\u00B5") }
    if name == "alpha" then { return Option.some(value: "\u03B1") }
    if name == "beta" then { return Option.some(value: "\u03B2") }
    if name == "gamma" then { return Option.some(value: "\u03B3") }
    if name == "delta" then { return Option.some(value: "\u03B4") }
    if name == "pi" then { return Option.some(value: "\u03C0") }
    if name == "sigma" then { return Option.some(value: "\u03C3") }
    if name == "omega" then { return Option.some(value: "\u03C9") }
    if name == "larr" then { return Option.some(value: "\u2190") }
    if name == "rarr" then { return Option.some(value: "\u2192") }
    if name == "uarr" then { return Option.some(value: "\u2191") }
    if name == "darr" then { return Option.some(value: "\u2193") }
    if name == "harr" then { return Option.some(value: "\u2194") }
    if name == "le" then { return Option.some(value: "\u2264") }
    if name == "ge" then { return Option.some(value: "\u2265") }
    if name == "ne" then { return Option.some(value: "\u2260") }
    if name == "infin" then { return Option.some(value: "\u221E") }
    if name == "radic" then { return Option.some(value: "\u221A") }
    if name == "sum" then { return Option.some(value: "\u2211") }
    if name == "prod" then { return Option.some(value: "\u220F") }
    if name == "int" then { return Option.some(value: "\u222B") }
    if name == "asymp" then { return Option.some(value: "\u2248") }
    if name == "equiv" then { return Option.some(value: "\u2261") }
    if name == "sub" then { return Option.some(value: "\u2282") }
    if name == "sup" then { return Option.some(value: "\u2283") }
    if name == "sube" then { return Option.some(value: "\u2286") }
    if name == "supe" then { return Option.some(value: "\u2287") }
    if name == "empty" then { return Option.some(value: "\u2205") }
    if name == "isin" then { return Option.some(value: "\u2208") }
    if name == "notin" then { return Option.some(value: "\u2209") }
    if name == "and" then { return Option.some(value: "\u2227") }
    if name == "or" then { return Option.some(value: "\u2228") }
    if name == "exist" then { return Option.some(value: "\u2203") }
    if name == "forall" then { return Option.some(value: "\u2200") }
    if name == "empty" then { return Option.some(value: "\u2205") }
    if name == "lceil" then { return Option.some(value: "\u2308") }
    if name == "rceil" then { return Option.some(value: "\u2309") }
    if name == "lfloor" then { return Option.some(value: "\u230A") }
    if name == "rfloor" then { return Option.some(value: "\u230B") }
    if name == "loz" then { return Option.some(value: "\u25CA") }
    if name == "spades" then { return Option.some(value: "\u2660") }
    if name == "clubs" then { return Option.some(value: "\u2663") }
    if name == "hearts" then { return Option.some(value: "\u2665") }
    if name == "diams" then { return Option.some(value: "\u2666") }
    return Option.none
}

function htmlescape_is_ascii_alnum(ch: character) -> boolean {
    let code = ch as integer
    return (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
}

function htmlescape_replacement_code(code: integer) -> integer {
    // Windows-1252 replacement table for numeric references 0x80..0x9F
    if code == 128 then { return 0x20AC }
    if code == 130 then { return 0x201A }
    if code == 131 then { return 0x0192 }
    if code == 132 then { return 0x201E }
    if code == 133 then { return 0x2026 }
    if code == 134 then { return 0x2020 }
    if code == 135 then { return 0x2021 }
    if code == 136 then { return 0x02C6 }
    if code == 137 then { return 0x2030 }
    if code == 138 then { return 0x0160 }
    if code == 139 then { return 0x2039 }
    if code == 140 then { return 0x0152 }
    if code == 142 then { return 0x017D }
    if code == 145 then { return 0x2018 }
    if code == 146 then { return 0x2019 }
    if code == 147 then { return 0x201C }
    if code == 148 then { return 0x201D }
    if code == 149 then { return 0x2022 }
    if code == 150 then { return 0x2013 }
    if code == 151 then { return 0x2014 }
    if code == 152 then { return 0x02DC }
    if code == 153 then { return 0x2122 }
    if code == 154 then { return 0x0161 }
    if code == 155 then { return 0x203A }
    if code == 156 then { return 0x0153 }
    if code == 158 then { return 0x017E }
    if code == 159 then { return 0x0178 }
    return code
}

record HtmlEscapeNumber {
    value: integer,
    digits: integer,
}

function htmlescape_parse_number(text: string, position: integer, hex: boolean) -> HtmlEscapeNumber {
    let mutable pos = position
    let mutable value = 0
    let mutable digits = 0
    while pos < text.length() {
        let ch = text[pos]
        let mutable digit = -1
        if ch >= '0' and ch <= '9' then {
            digit = (ch as integer) - 48
        } else if hex and ch >= 'a' and ch <= 'f' then {
            digit = (ch as integer) - 87
        } else if hex and ch >= 'A' and ch <= 'F' then {
            digit = (ch as integer) - 55
        }
        if digit < 0 then { break }
        if hex then {
            value = value * 16 + digit
        } else {
            value = value * 10 + digit
        }
        if value > 0x10FFFF then { value = 0x10FFFF }
        digits += 1
        pos += 1
    }
    return HtmlEscapeNumber(value: value, digits: digits)
}

function htmlescape_unescape_string(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    let length = text.length()
    while i < length {
        let ch = text[i]
        if ch != '&' then {
            out.append_char(ch)
            i += 1
            continue
        }
        // Numeric reference &#NNN; or &#xHHH;
        if i + 1 < length and text[i + 1] == '#' then {
            let mutable pos = i + 2
            let mutable hex = false
            if pos < length and (text[pos] == 'x' or text[pos] == 'X') then {
                hex = true
                pos += 1
            }
            let parsed = htmlescape_parse_number(text, pos, hex)
            if parsed.digits > 0 then {
                let code = htmlescape_replacement_code(parsed.value)
                let end_pos = pos + parsed.digits
                let mutable after = end_pos
                if after < length and text[after] == ';' then {
                    after += 1
                }
                if code == 0 then {
                    out.append_char('\uFFFD')
                } else if code >= 0x80 and code <= 0x9F and htmlescape_replacement_code(code) != code then {
                    out.append_char(htmlescape_replacement_code(code) as character)
                } else if code <= 0x10FFFF and not (code >= 0xD800 and code <= 0xDFFF) then {
                    out.append_char(code as character)
                }
                i = after
                continue
            }
        }
        // Named entity: find ';' within 32 chars
        let mutable semi = i + 1
        while semi < length and semi - i <= 33 and text[semi] != ';' and htmlescape_is_ascii_alnum(text[semi]) {
            semi += 1
        }
        if semi < length and text[semi] == ';' and semi > i + 1 then {
            let name = text[from i + 1 until semi]
            when htmlescape_named_entity(name) is {
                Option.some(value: replacement) => {
                    out.append(replacement)
                    i = semi + 1
                    continue
                }
                Option.none => { }
            }
        }
        // Legacy entity without semicolon (amp, lt, gt, quot, nbsp, copy, reg)
        let mutable legacy_len = 0
        if i + 3 < length and text[from i + 1 until i + 3] == "lt" then {
            legacy_len = 2
        } else if i + 4 < length and text[from i + 1 until i + 4] == "amp" then {
            legacy_len = 3
        } else if i + 4 < length and text[from i + 1 until i + 4] == "gt" then {
            legacy_len = 2
        } else if i + 5 < length and text[from i + 1 until i + 5] == "quot" then {
            legacy_len = 4
        } else if i + 5 < length and text[from i + 1 until i + 5] == "nbsp" then {
            legacy_len = 4
        }
        if legacy_len > 0 then {
            let name = text[from i + 1 until i + 1 + legacy_len]
            let next = text[i + 1 + legacy_len]
            // legacy entities only recognized when not followed by alnum or '='
            if not htmlescape_is_ascii_alnum(next) and next != '=' then {
                when htmlescape_named_entity(name) is {
                    Option.some(value: replacement) => {
                        out.append(replacement)
                        i = i + 1 + legacy_len
                        continue
                    }
                    Option.none => { }
                }
            }
        }
        out.append_char('&')
        i += 1
    }
    return out.to_string()
}

function htmlescape_should_escape(ch: character) -> boolean {
    let code = ch as integer
    return code == 38 or code == 39 or code == 60 or code == 62 or code == 34
}

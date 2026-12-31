// X standard library: HTML escaping helpers (module htmlescape)
//
// Pairs with the html module: EscapeString escapes the five HTML special
// characters, UnescapeString decodes named and numeric character references
// (semicolon-terminated entities plus the common legacy entities without
// semicolons), and helper predicates classify special characters.

module htmlescape

import errors
import htmlentities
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
    when htmlentities.lookup(name) is {
        Option.some(value: decoded) => { return Option.some(value: decoded) }
        Option.none => { }
    }
    return htmlentities.lookup(name + ";")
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
    let length = text.length()
    let mutable i = 0
    while i < length {
        let start = i
        if text[i] != '&' then {
            out.append_char(text[i])
            i += 1
            continue
        }
        if i + 1 >= length then {
            out.append_char('&')
            i += 1
            continue
        }
        if text[i + 1] == '#' then {
            if length - i <= 3 then {
                out.append_char('&')
                i += 1
                continue
            }
            let mutable pos = i + 2
            let mutable hex = false
            if pos < length and (text[pos] == 'x' or text[pos] == 'X') then {
                hex = true
                pos += 1
            }
            let digit_start = pos
            let mutable value = 0
            while pos < length {
                let ch = text[pos]
                let mutable digit = -1
                if ch >= '0' and ch <= '9' then {
                    digit = (ch as integer) - 48
                } else if hex and ch >= 'a' and ch <= 'f' then {
                    digit = (ch as integer) - 87
                } else if hex and ch >= 'A' and ch <= 'F' then {
                    digit = (ch as integer) - 55
                }
                if digit < 0 then {
                    if ch == ';' then { pos += 1 }
                    break
                }
                if value <= 1114111 then {
                    if hex then { value = value * 16 + digit } else { value = value * 10 + digit }
                    if value > 1114111 then { value = 1114112 }
                }
                pos += 1
            }
            if pos == digit_start or pos - i <= 3 then {
                out.append_char('&')
                i += 1
                continue
            }
            let mutable code = value
            if code == 0 or (code >= 55296 and code <= 57343) or code > 1114111 then {
                code = 65533
            } else if code >= 128 and code <= 159 then {
                code = htmlescape_replacement_code(code)
            }
            out.append_char(code as character)
            i = pos
            continue
        }
        let mutable pos = i + 1
        while pos < length {
            let ch = text[pos]
            let code = ch as integer
            let alnum = (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
            if not alnum and ch != ';' then { break }
            pos += 1
            if ch == ';' then { break }
        }
        let entity_name = text[from i + 1 until pos]
        if entity_name.length() == 0 then {
            out.append_char('&')
            i += 1
            continue
        }
        when htmlentities.lookup(entity_name) is {
            Option.some(value: decoded) => {
                out.append_string(decoded)
                i = pos
                continue
            }
            Option.none => { }
        }
        let mutable matched_len = 0
        let mutable matched_text = ""
        let mutable max_len = entity_name.length() - 1
        if max_len > 6 then { max_len = 6 }
        let mutable j = max_len
        while j > 1 and matched_len == 0 {
            let prefix = entity_name[from 0 until j]
            when htmlentities.lookup(prefix) is {
                Option.some(value: decoded) => {
                    matched_len = j
                    matched_text = decoded
                }
                Option.none => { }
            }
            j -= 1
        }
        if matched_len > 0 then {
            out.append_string(matched_text)
            i = i + matched_len + 1
            continue
        }
        out.append_string(text[from start until pos])
        i = pos
    }
    return out.to_string()
}

function htmlescape_should_escape(ch: character) -> boolean {
    let code = ch as integer
    return code == 38 or code == 39 or code == 60 or code == 62 or code == 34
}

// HTML escaping helpers (html package): escape/unescape text for HTML content.

module html

import bytes
import errors
import htmlentities
import strings

function html_escape_string(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        if ch == '&' then { out.append_string("&amp;") }
        else if ch == '\'' then { out.append_string("&#39;") }
        else if ch == '<' then { out.append_string("&lt;") }
        else if ch == '>' then { out.append_string("&gt;") }
        else if ch == '"' then { out.append_string("&#34;") }
        else if ch == '\x00' then { out.append_string("\uFFFD") }
        else { out.append_char(ch) }
        i += 1
    }
    return out.to_string()
}

function html_entity_name(code: integer) -> string {
    if code == 38 then { return "amp" }
    if code == 39 then { return "#39" }
    if code == 60 then { return "lt" }
    if code == 62 then { return "gt" }
    if code == 34 then { return "#34" }
    if code == 160 then { return "nbsp" }
    if code == 169 then { return "copy" }
    if code == 174 then { return "reg" }
    return ""
}

// Returns the Unicode code point for a named entity (without '&' or ';'), or
// -1 when unknown.  Covers the original names plus common HTML4/HTML5 names.
function html_named_codepoint(name: string) -> integer {
    let mutable found = htmlentities.lookup(name)
    when found is {
        Option.some(value: decoded) => {
            if decoded.length() >= 1 then { return decoded[0] as integer }
        }
        Option.none => {
            found = htmlentities.lookup(name + ";")
            when found is {
                Option.some(value: decoded) => {
                    if decoded.length() >= 1 then { return decoded[0] as integer }
                }
                Option.none => { }
            }
        }
    }
    return -1
}

function html_legacy_named(name: string) -> boolean {
    when htmlentities.lookup(name) is {
        Option.some(value: _) => { return name != "apos" }
        Option.none => { return false }
    }
}

function html_code_to_string(code: integer) -> string {
    let mutable x = code
    if x == 0 or (x >= 55296 and x <= 57343) or x > 1114111 then {
        x = 65533
    }
    if x >= 128 and x <= 159 then {
        if x == 128 then { x = 8364 }
        else if x == 130 then { x = 8218 }
        else if x == 131 then { x = 402 }
        else if x == 132 then { x = 8222 }
        else if x == 133 then { x = 8230 }
        else if x == 134 then { x = 8224 }
        else if x == 135 then { x = 8225 }
        else if x == 136 then { x = 710 }
        else if x == 137 then { x = 8240 }
        else if x == 138 then { x = 352 }
        else if x == 139 then { x = 8249 }
        else if x == 140 then { x = 338 }
        else if x == 142 then { x = 381 }
        else if x == 145 then { x = 8216 }
        else if x == 146 then { x = 8217 }
        else if x == 147 then { x = 8220 }
        else if x == 148 then { x = 8221 }
        else if x == 149 then { x = 8226 }
        else if x == 150 then { x = 8211 }
        else if x == 151 then { x = 8212 }
        else if x == 152 then { x = 732 }
        else if x == 153 then { x = 8482 }
        else if x == 154 then { x = 353 }
        else if x == 155 then { x = 8250 }
        else if x == 156 then { x = 339 }
        else if x == 158 then { x = 382 }
        else if x == 159 then { x = 376 }
    }
    return string(x as character)
}

function html_unescape_entity(name: string) -> string {
    when htmlentities.lookup(name) is {
        Option.some(value: decoded) => { return decoded }
        Option.none => { }
    }
    when htmlentities.lookup(name + ";") is {
        Option.some(value: decoded) => { return decoded }
        Option.none => { }
    }
    if name.length() >= 2 and name[0] == '#' then {
        let code_result = parse_entity_number(name)
        when code_result is {
            Result.ok(value: entity) => {
                return html_code_to_string(entity.code)
            }
            Result.error(problem: e) => { return "" }
        }
    }
    return ""
}

record HtmlEntityCode {
    code: integer,
}

function parse_entity_number(name: string) -> Result<HtmlEntityCode, Error> {
    let mutable start = 1
    let mutable radix = 10
    if start < name.length() and (name[start] == 'x' or name[start] == 'X') then {
        radix = 16
        start = 2
    }
    if start >= name.length() then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "html: bad entity"))
    }
    let mutable value = 0
    let mutable i = start
    while i < name.length() {
        let c = name[i] as integer
        let mutable digit = -1
        if c >= 48 and c <= 57 then { digit = c - 48 }
        else if radix == 16 and c >= 97 and c <= 102 then { digit = c - 87 }
        else if radix == 16 and c >= 65 and c <= 70 then { digit = c - 55 }
        if digit < 0 or digit >= radix then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "html: bad entity"))
        }
        if value <= 1114111 then {
            value = value * radix + digit
            if value > 1114111 then { value = 1114112 }
        }
        i += 1
    }
    return Result.ok(value: HtmlEntityCode(code: value))
}

function html_unescape_string(text: string) -> string {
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
            out.append_string(html_code_to_string(value))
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

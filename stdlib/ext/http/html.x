// HTML escaping helpers (html package): escape/unescape text for HTML content.

module html

import bytes
import errors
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
    if name == "amp" then { return 38 }
    if name == "lt" then { return 60 }
    if name == "gt" then { return 62 }
    if name == "quot" then { return 34 }
    if name == "apos" then { return 39 }
    if name == "nbsp" then { return 160 }
    if name == "copy" then { return 169 }
    if name == "reg" then { return 174 }
    if name == "not" then { return 172 }
    if name == "notin" then { return 8713 }
    if name == "aacute" then { return 225 }
    if name == "Aacute" then { return 193 }
    if name == "eacute" then { return 233 }
    if name == "Eacute" then { return 201 }
    if name == "iacute" then { return 237 }
    if name == "Iacute" then { return 205 }
    if name == "oacute" then { return 243 }
    if name == "Oacute" then { return 211 }
    if name == "uacute" then { return 250 }
    if name == "Uacute" then { return 218 }
    if name == "agrave" then { return 224 }
    if name == "Agrave" then { return 192 }
    if name == "egrave" then { return 232 }
    if name == "Egrave" then { return 200 }
    if name == "igrave" then { return 236 }
    if name == "Igrave" then { return 204 }
    if name == "ograve" then { return 242 }
    if name == "Ograve" then { return 210 }
    if name == "ugrave" then { return 249 }
    if name == "Ugrave" then { return 217 }
    if name == "acirc" then { return 226 }
    if name == "Acirc" then { return 194 }
    if name == "ecirc" then { return 234 }
    if name == "Ecirc" then { return 202 }
    if name == "icirc" then { return 238 }
    if name == "Icirc" then { return 206 }
    if name == "ocirc" then { return 244 }
    if name == "Ocirc" then { return 212 }
    if name == "ucirc" then { return 251 }
    if name == "Ucirc" then { return 219 }
    if name == "auml" then { return 228 }
    if name == "Auml" then { return 196 }
    if name == "euml" then { return 235 }
    if name == "Euml" then { return 203 }
    if name == "iuml" then { return 239 }
    if name == "Iuml" then { return 207 }
    if name == "ouml" then { return 246 }
    if name == "Ouml" then { return 214 }
    if name == "uuml" then { return 252 }
    if name == "Uuml" then { return 220 }
    if name == "atilde" then { return 227 }
    if name == "Atilde" then { return 195 }
    if name == "ntilde" then { return 241 }
    if name == "Ntilde" then { return 209 }
    if name == "otilde" then { return 245 }
    if name == "Otilde" then { return 213 }
    if name == "ccedil" then { return 231 }
    if name == "Ccedil" then { return 199 }
    if name == "szlig" then { return 223 }
    if name == "yuml" then { return 255 }
    if name == "Yuml" then { return 376 }
    if name == "trade" then { return 8482 }
    if name == "euro" then { return 8364 }
    if name == "pound" then { return 163 }
    if name == "yen" then { return 165 }
    if name == "cent" then { return 162 }
    if name == "curren" then { return 164 }
    if name == "brvbar" then { return 166 }
    if name == "uml" then { return 168 }
    if name == "ordf" then { return 170 }
    if name == "laquo" then { return 171 }
    if name == "shy" then { return 173 }
    if name == "macr" then { return 175 }
    if name == "deg" then { return 176 }
    if name == "plusmn" then { return 177 }
    if name == "sup2" then { return 178 }
    if name == "sup3" then { return 179 }
    if name == "acute" then { return 180 }
    if name == "micro" then { return 181 }
    if name == "para" then { return 182 }
    if name == "middot" then { return 183 }
    if name == "cedil" then { return 184 }
    if name == "sup1" then { return 185 }
    if name == "ordm" then { return 186 }
    if name == "raquo" then { return 187 }
    if name == "frac14" then { return 188 }
    if name == "frac12" then { return 189 }
    if name == "frac34" then { return 190 }
    if name == "iquest" then { return 191 }
    if name == "times" then { return 215 }
    if name == "divide" then { return 247 }
    if name == "iexcl" then { return 161 }
    if name == "hellip" then { return 8230 }
    if name == "mdash" then { return 8212 }
    if name == "ndash" then { return 8211 }
    if name == "lsquo" then { return 8216 }
    if name == "rsquo" then { return 8217 }
    if name == "ldquo" then { return 8220 }
    if name == "rdquo" then { return 8221 }
    if name == "bull" then { return 8226 }
    if name == "dagger" then { return 8224 }
    if name == "Dagger" then { return 8225 }
    if name == "permil" then { return 8240 }
    if name == "lsaquo" then { return 8249 }
    if name == "rsaquo" then { return 8250 }
    if name == "alpha" then { return 945 }
    if name == "beta" then { return 946 }
    if name == "gamma" then { return 947 }
    if name == "delta" then { return 948 }
    if name == "pi" then { return 960 }
    if name == "sigma" then { return 963 }
    if name == "omega" then { return 969 }
    if name == "Delta" then { return 916 }
    if name == "Omega" then { return 937 }
    if name == "infin" then { return 8734 }
    if name == "ne" then { return 8800 }
    if name == "le" then { return 8804 }
    if name == "ge" then { return 8805 }
    if name == "larr" then { return 8592 }
    if name == "rarr" then { return 8594 }
    if name == "uarr" then { return 8593 }
    if name == "darr" then { return 8595 }
    if name == "harr" then { return 8596 }
    return -1
}

function html_legacy_named(name: string) -> boolean {
    if name == "apos" then { return false }
    let value = html_named_codepoint(name)
    return value >= 32 and value < 256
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
    let value = html_named_codepoint(name)
    if value >= 0 then {
        return html_code_to_string(value)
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
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        if ch != '&' then {
            out.append_char(ch)
            i += 1
            continue
        }
        if i + 1 >= text.length() then {
            out.append_char('&')
            i += 1
            continue
        }
        if text[i + 1] == '#' then {
            let remaining = text.length() - i
            if remaining <= 3 then {
                out.append_char('&')
                i += 1
                continue
            }
            let mutable pos = i + 2
            let mutable radix = 10
            if pos < text.length() and (text[pos] == 'x' or text[pos] == 'X') then {
                radix = 16
                pos += 1
            }
            let mutable x = 0
            let mutable keep_parsing = true
            while pos < text.length() and keep_parsing {
                let c = text[pos] as integer
                let mutable digit = -1
                if c >= 48 and c <= 57 then { digit = c - 48 }
                else if radix == 16 and c >= 97 and c <= 102 then { digit = c - 87 }
                else if radix == 16 and c >= 65 and c <= 70 then { digit = c - 55 }
                if digit >= 0 and digit < radix then {
                    if x <= 1114111 then {
                        x = x * radix + digit
                        if x > 1114111 then { x = 1114112 }
                    }
                    pos += 1
                } else {
                    if text[pos] == ';' then { pos += 1 }
                    keep_parsing = false
                }
            }
            let consumed = pos - i
            if consumed <= 3 then {
                out.append_char('&')
                i += 1
                continue
            }
            out.append_string(html_code_to_string(x))
            i = pos
            continue
        }
        // Named entity: consume ASCII letters/digits, optionally including ';'.
        let mutable pos = i + 1
        while pos < text.length() {
            let c = text[pos] as integer
            let alnum = (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122)
            if not alnum then { break }
            pos += 1
        }
        let mutable has_semi = false
        if pos < text.length() and text[pos] == ';' then {
            has_semi = true
        }
        let name = text[from i + 1 until pos]
        if has_semi then {
            let value = html_named_codepoint(name)
            if value >= 0 then {
                out.append_string(html_code_to_string(value))
                i = pos + 1
                continue
            }
            // Longest legacy prefix before the semicolon (e.g. &notit; -> ¬it;).
            let mutable j = name.length() - 1
            let mutable matched = false
            while j > 1 and not matched {
                let prefix = name[from 0 until j]
                if html_legacy_named(prefix) then {
                    out.append_string(html_code_to_string(html_named_codepoint(prefix)))
                    i = i + 1 + j
                    matched = true
                } else {
                    j -= 1
                }
            }
            if matched then { continue }
            out.append_char('&')
            i += 1
        } else {
            if name.length() > 0 and html_legacy_named(name) then {
                out.append_string(html_code_to_string(html_named_codepoint(name)))
                i = pos
                continue
            }
            let mutable j = name.length() - 1
            let mutable matched = false
            while j > 1 and not matched {
                let prefix = name[from 0 until j]
                if html_legacy_named(prefix) then {
                    out.append_string(html_code_to_string(html_named_codepoint(prefix)))
                    i = i + 1 + j
                    matched = true
                } else {
                    j -= 1
                }
            }
            if matched then { continue }
            out.append_char('&')
            i += 1
        }
    }
    return out.to_string()
}

// X standard library: Internet message and address parsing (module mail)
//
// Implements RFC 5322 address lists, message headers/body parsing, and
// RFC 5322 date parsing, following the API shape of Go's net/mail package.

module mail

import bytes
import errors
import mime
import netip
import parse
import strings

constant MAIL_ERR_HEADER_NOT_PRESENT = "mail: no such header"

record MailAddress {
    name: string,
    address: string,
}

record MailAddressParser {
    strict: boolean,
    word_decoder: Option<MimeWordDecoder>,
}

record MailHeaderField {
    key: string,
    value: string,
}

record MailHeader {
    entries: [MailHeaderField],
}

record MailMessage {
    header: MailHeader,
    body: Bytes,
}

function mail_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function mail_header_not_present(key: string) -> Error {
    return errors.new(kind: ErrorKind.not_found, message: MAIL_ERR_HEADER_NOT_PRESENT)
}

function mail_new_address_parser() -> MailAddressParser {
    return MailAddressParser(strict: false, word_decoder: Option.none)
}

function mail_address_new(name: string, address: string) -> MailAddress {
    return MailAddress(name: name, address: address)
}

function mail_is_atext(ch: character) -> boolean {
    let code = ch as integer
    if code >= 48 and code <= 57 then { return true }
    if code >= 65 and code <= 90 then { return true }
    if code >= 97 and code <= 122 then { return true }
    if ch == '!' or ch == '#' or ch == '$' or ch == '%' or ch == '&' or ch == '\'' then { return true }
    if ch == '*' or ch == '+' or ch == '-' or ch == '/' or ch == '=' or ch == '?' then { return true }
    if ch == '^' or ch == '_' or ch == '`' or ch == '{' or ch == '|' or ch == '}' or ch == '~' then { return true }
    return false
}

function mail_is_letter(ch: character) -> boolean {
    let code = ch as integer
    return (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
}

function mail_is_digit_ch(ch: character) -> boolean {
    let code = ch as integer
    return code >= 48 and code <= 57
}

function mail_parse_digits(text: string) -> Result<integer, Error> {
    if text.length() == 0 then {
        return Result.error(problem: mail_error("mail: invalid date number: " + text))
    }
    let mutable value = 0
    let mutable i = 0
    while i < text.length() {
        if not mail_is_digit_ch(text[i]) then {
            return Result.error(problem: mail_error("mail: invalid date number: " + text))
        }
        value = value * 10 + ((text[i] as integer) - 48)
        if value > 100000000 then {
            return Result.error(problem: mail_error("mail: invalid date number: " + text))
        }
        i += 1
    }
    return Result.ok(value: value)
}

// Scans an RFC 5322 quoted-string starting at the opening quote.
function mail_scan_quoted(text: string, start: integer) -> Result<(string, integer), Error> {
    let mutable out = new_string_builder()
    let mutable i = start + 1
    let mutable closed = false
    while i < text.length() and not closed {
        let ch = text[i]
        if ch == '\\' then {
            if i + 1 >= text.length() then {
                return Result.error(problem: mail_error("mail: unclosed quoted-string"))
            }
            let nxt = text[i + 1]
            let ncode = nxt as integer
            if not (ncode == 9 or (ncode >= 32 and ncode <= 126)) then {
                return Result.error(problem: mail_error("mail: bad character in quoted-string"))
            }
            out.append_char(nxt)
            i += 2
        } else if ch == '"' then {
            closed = true
            i += 1
        } else {
            let code = ch as integer
            if code == 9 or (code >= 32 and code <= 126) then {
                out.append_char(ch)
                i += 1
            } else {
                return Result.error(problem: mail_error("mail: bad character in quoted-string"))
            }
        }
    }
    if not closed then {
        return Result.error(problem: mail_error("mail: unclosed quoted-string"))
    }
    return Result.ok(value: (out.to_string(), i))
}

// Parses an RFC 5322 domain-literal starting at '['.
function mail_scan_domain_literal(text: string, start: integer) -> Result<(string, integer), Error> {
    let mutable i = start + 1
    let mutable out = new_string_builder()
    let mutable closed = false
    while i < text.length() and not closed {
        let ch = text[i]
        if ch == ']' then {
            closed = true
            i += 1
        } else if ch == '[' or ch == '\\' then {
            return Result.error(problem: mail_error("mail: bad character in domain-literal"))
        } else {
            let code = ch as integer
            if code < 33 or code > 126 then {
                return Result.error(problem: mail_error("mail: bad character in domain-literal"))
            }
            out.append_char(ch)
            i += 1
        }
    }
    if not closed then {
        return Result.error(problem: mail_error("mail: unclosed domain-literal"))
    }
    let dtext = out.to_string()
    let mutable valid = false
    if strings.starts_with(dtext, "IPv6:") then {
        let addr_text = dtext[from 5 until dtext.length()]
        when netip.parse_addr(addr_text) is {
            Result.ok(value: ip) => { valid = netip.addr_is6(ip) }
            Result.error(problem: e) => { valid = false }
        }
    } else if dtext.length() > 0 then {
        when netip.parse_addr(dtext) is {
            Result.ok(value: ip) => { valid = netip.addr_is4(ip) }
            Result.error(problem: e) => { valid = false }
        }
    }
    if not valid then {
        return Result.error(problem: mail_error("mail: invalid IP address in domain-literal: " + dtext))
    }
    return Result.ok(value: ("[" + dtext + "]", i))
}

// Parses a single RFC 5322 addr-spec into its normalized local@domain text.
function mail_parse_addr_spec(text: string) -> Result<string, Error> {
    let trimmed = strings.trim(text)
    if trimmed.length() == 0 then {
        return Result.error(problem: mail_error("mail: empty address"))
    }
    let mutable local = ""
    let mutable at_pos = -1
    if trimmed[0] == '"' then {
        let quoted = mail_scan_quoted(trimmed, 0)
        let mutable next = 0
        when quoted is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: pair) => {
                let (content, end_pos) = pair
                local = content
                next = end_pos
            }
        }
        if local.length() == 0 then {
            return Result.error(problem: mail_error("mail: empty quoted string in addr-spec"))
        }
        if next >= trimmed.length() or trimmed[next] != '@' then {
            return Result.error(problem: mail_error("mail: missing @ in addr-spec"))
        }
        at_pos = next
    } else {
        let mutable i = 0
        let mutable stop = false
        while i < trimmed.length() and not stop {
            let ch = trimmed[i]
            if ch == '@' then {
                at_pos = i
                stop = true
            } else if ch == '.' or mail_is_atext(ch) then {
                i += 1
            } else {
                return Result.error(problem: mail_error("mail: invalid address: " + trimmed))
            }
        }
        if at_pos <= 0 then {
            return Result.error(problem: mail_error("mail: missing @ in addr-spec"))
        }
        local = trimmed[from 0 until at_pos]
        if local.length() == 0 or local[0] == '.' or local[local.length() - 1] == '.' then {
            return Result.error(problem: mail_error("mail: invalid dot-atom in address"))
        }
        let mutable k = 0
        while k + 1 < local.length() {
            if local[k] == '.' and local[k + 1] == '.' then {
                return Result.error(problem: mail_error("mail: invalid dot-atom in address"))
            }
            k += 1
        }
    }
    if at_pos < 0 or at_pos >= trimmed.length() - 1 then {
        return Result.error(problem: mail_error("mail: missing domain in addr-spec"))
    }
    let domain_text = trimmed[from at_pos + 1 until trimmed.length()]
    let mutable domain = ""
    if domain_text[0] == '[' then {
        let literal = mail_scan_domain_literal(domain_text, 0)
        when literal is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: pair) => {
                let (lit, end_pos) = pair
                if end_pos != domain_text.length() then {
                    return Result.error(problem: mail_error("mail: trailing text after domain-literal"))
                }
                domain = lit
            }
        }
    } else {
        if domain_text.length() == 0 or domain_text[0] == '.' or domain_text[domain_text.length() - 1] == '.' then {
            return Result.error(problem: mail_error("mail: invalid domain in address"))
        }
        let mutable i = 0
        while i < domain_text.length() {
            let ch = domain_text[i]
            if ch == '.' or mail_is_atext(ch) then {
                if ch == '.' and i + 1 < domain_text.length() and domain_text[i + 1] == '.' then {
                    return Result.error(problem: mail_error("mail: invalid domain in address"))
                }
            } else {
                return Result.error(problem: mail_error("mail: invalid domain in address"))
            }
            i += 1
        }
        domain = domain_text
    }
    return Result.ok(value: local + "@" + domain)
}

// Decodes a display-name phrase containing atoms and quoted-strings.
function mail_decode_phrase(text: string) -> Result<string, Error> {
    let mutable words: [string] = []
    let mutable i = 0
    let trimmed = strings.trim(text)
    while i < trimmed.length() {
        let ch = trimmed[i]
        if ch == ' ' or ch == '\t' then {
            i += 1
        } else if ch == '"' then {
            let quoted = mail_scan_quoted(trimmed, i)
            when quoted is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: pair) => {
                    let (content, end_pos) = pair
                    words.push(content)
                    i = end_pos
                }
            }
        } else {
            let mutable b = new_string_builder()
            let mutable stop = false
            while i < trimmed.length() and not stop {
                let c = trimmed[i]
                if c == ' ' or c == '\t' or c == '"' then {
                    stop = true
                } else {
                    let code = c as integer
                    if code < 32 and code != 9 or code == 127 then {
                        return Result.error(problem: mail_error("mail: invalid character in display name"))
                    }
                    b.append_char(c)
                    i += 1
                }
            }
            let word = b.to_string()
            if word.length() > 0 then { words.push(word) }
        }
    }
    return Result.ok(value: strings.join(words, " "))
}

// Extracts a trailing parenthetical comment (used as a display name when
// the address has no angle-addr), honouring nesting and backslash escapes.
function mail_trailing_comment(text: string) -> Option<string> {
    let mutable i = 0
    let mutable in_quote = false
    let mutable escaped = false
    let mutable depth = 0
    let mutable comment_start = -1
    let mutable content_b = new_string_builder()
    let mutable result: Option<string> = Option.none
    while i < text.length() {
        let ch = text[i]
        if escaped then {
            if depth > 0 then { content_b.append_char(ch) }
            escaped = false
        } else if in_quote then {
            if ch == '\\' then { escaped = true }
            else if ch == '"' then { in_quote = false }
        } else if ch == '"' and depth == 0 then {
            in_quote = true
        } else if ch == '(' then {
            if depth == 0 then {
                comment_start = i
                content_b = new_string_builder()
            } else {
                content_b.append_char(ch)
            }
            depth += 1
        } else if ch == ')' then {
            if depth > 0 then {
                depth -= 1
                if depth == 0 then {
                    let tail = strings.trim(text[from i + 1 until text.length()])
                    if tail.length() == 0 and strings.trim(text[from 0 until comment_start]).length() > 0 then {
                        let words = strings.fields(content_b.to_string())
                        result = Option.some(value: strings.join(words, " "))
                    }
                } else {
                    content_b.append_char(ch)
                }
            }
        } else if depth > 0 then {
            if ch == '\\' then {
                escaped = true
            } else {
                content_b.append_char(ch)
            }
        }
        i += 1
    }
    return result
}

function mail_find_top_level(text: string, target: character, start: integer) -> Option<integer> {
    let mutable i = start
    let mutable in_quote = false
    let mutable escaped = false
    let mutable paren = 0
    let mutable angle = 0
    let mutable bracket = 0
    while i < text.length() {
        let ch = text[i]
        if escaped then {
            escaped = false
        } else if in_quote then {
            if ch == '\\' then { escaped = true }
            else if ch == '"' then { in_quote = false }
        } else if paren > 0 then {
            if ch == '\\' then { escaped = true }
            else if ch == '(' then { paren += 1 }
            else if ch == ')' then { paren -= 1 }
        } else if bracket > 0 then {
            if ch == ']' then { bracket -= 1 }
        } else if ch == '"' then {
            in_quote = true
        } else if ch == '(' then {
            paren = 1
        } else if ch == '[' then {
            bracket += 1
        } else if ch == '<' then {
            angle += 1
            if target == '<' and angle == 1 then { return Option.some(value: i) }
        } else if ch == '>' then {
            if target == '>' and angle > 0 then { return Option.some(value: i) }
            if angle > 0 then { angle -= 1 }
        } else if angle == 0 and ch == target then {
            return Option.some(value: i)
        }
        i += 1
    }
    return Option.none
}

function mail_find_group_colon(text: string) -> Option<integer> {
    let mutable i = 0
    let mutable in_quote = false
    let mutable escaped = false
    let mutable paren = 0
    let mutable bracket = 0
    while i < text.length() {
        let ch = text[i]
        if escaped then {
            escaped = false
        } else if in_quote then {
            if ch == '\\' then { escaped = true }
            else if ch == '"' then { in_quote = false }
        } else if paren > 0 then {
            if ch == '\\' then { escaped = true }
            else if ch == '(' then { paren += 1 }
            else if ch == ')' then { paren -= 1 }
        } else if bracket > 0 then {
            if ch == ']' then { bracket -= 1 }
        } else if ch == '"' then {
            in_quote = true
        } else if ch == '(' then {
            paren = 1
        } else if ch == '[' then {
            bracket += 1
        } else if ch == ':' then {
            return Option.some(value: i)
        } else if ch == ',' or ch == ';' or ch == '@' or ch == '<' or ch == '>' then {
            return Option.none
        }
        i += 1
    }
    return Option.none
}

function mail_unquote(text: string) -> string {
    let trimmed = strings.trim(text)
    if trimmed.length() >= 2 and trimmed[0] == '"' and trimmed[trimmed.length() - 1] == '"' then {
        let mutable out = new_string_builder()
        let mutable i = 1
        while i < trimmed.length() - 1 {
            let ch = trimmed[i]
            if ch == '\\' and i + 1 < trimmed.length() - 1 then {
                i += 1
                out.append_char(trimmed[i])
            } else {
                out.append_char(ch)
            }
            i += 1
        }
        return out.to_string()
    }
    return trimmed
}

function mail_local_needs_quote(local: string) -> boolean {
    if local.length() == 0 then { return true }
    let mutable i = 0
    while i < local.length() {
        let ch = local[i]
        if mail_is_atext(ch) then {
            // ok
        } else if ch == '.' and i > 0 and i + 1 < local.length() and local[i - 1] != '.' and local[i + 1] != '.' then {
            // dot-atom separator ok
        } else {
            return true
        }
        i += 1
    }
    return false
}

function mail_last_at(address: string) -> integer {
    let mutable found = -1
    let mutable i = 0
    while i < address.length() {
        if address[i] == '@' then { found = i }
        i += 1
    }
    return found
}

function mail_format_address(address: string) -> string {
    let at_pos = mail_last_at(address)
    if at_pos < 0 then { return address }
    let local = address[from 0 until at_pos]
    let domain = address[from at_pos + 1 until address.length()]
    if not mail_local_needs_quote(local) then {
        return address
    }
    let mutable out = new_string_builder()
    out.append_char('"')
    let mutable i = 0
    while i < local.length() {
        let ch = local[i]
        if ch == '\\' or ch == '"' then { out.append_char('\\') }
        out.append_char(ch)
        i += 1
    }
    out.append_char('"')
    out.append_char('@')
    out.append(domain)
    return out.to_string()
}

function mail_address_string(address: MailAddress) -> string {
    let formatted = mail_format_address(address.address)
    if address.name.length() == 0 then {
        return formatted
    }
    let mutable needs_quote = false
    let mutable i = 0
    while i < address.name.length() {
        let ch = address.name[i]
        if not mail_is_atext(ch) and ch != ' ' and ch != '.' then {
            needs_quote = true
        }
        i += 1
    }
    if not needs_quote then {
        return address.name + " <" + formatted + ">"
    }
    let mutable out = new_string_builder()
    out.append_char('"')
    let mutable j = 0
    while j < address.name.length() {
        let ch = address.name[j]
        if ch == '\\' or ch == '"' then {
            out.append_char('\\')
        }
        out.append_char(ch)
        j += 1
    }
    out.append_char('"')
    out.append_char(' ')
    out.append_char('<')
    out.append(formatted)
    out.append_char('>')
    return out.to_string()
}

function mail_strip_comments(text: string) -> Result<string, Error> {
    let mutable out = new_string_builder()
    let mutable i = 0
    let mutable depth = 0
    let mutable in_quote = false
    let mutable escaped = false
    while i < text.length() {
        let ch = text[i]
        if escaped then {
            if depth == 0 then { out.append_char(ch) }
            escaped = false
        } else if in_quote then {
            out.append_char(ch)
            if ch == '\\' then { escaped = true }
            else if ch == '"' then { in_quote = false }
        } else if ch == '"' then {
            in_quote = true
            out.append_char(ch)
        } else if ch == '(' then {
            depth += 1
        } else if ch == ')' then {
            if depth == 0 then { return Result.error(problem: mail_error("mail: unmatched ')'")) }
            depth -= 1
        } else if depth == 0 then {
            out.append_char(ch)
        }
        i += 1
    }
    if depth != 0 then { return Result.error(problem: mail_error("mail: unclosed comment")) }
    if in_quote then { return Result.error(problem: mail_error("mail: unclosed quoted string")) }
    return Result.ok(value: out.to_string())
}

function mail_validate_address(address: string) -> boolean {
    when mail_parse_addr_spec(address) is {
        Result.ok(value: normalized) => { return true }
        Result.error(problem: e) => { return false }
    }
}

function mail_parse_address_inner(text: string) -> Result<MailAddress, Error> {
    let stripped_result = mail_strip_comments(text)
    let mutable stripped = ""
    when stripped_result is {
        Result.ok(value: s) => { stripped = s }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let trimmed = strings.trim(stripped)
    if trimmed.length() == 0 then {
        return Result.error(problem: mail_error("mail: empty address"))
    }
    let left = mail_find_top_level(stripped, '<', 0)
    let right = mail_find_top_level(stripped, '>', 0)
    let mutable has_angle = false
    let mutable lpos = -1
    let mutable rpos = -1
    when left is {
        Option.some(value: l) => { has_angle = true; lpos = l }
        Option.none => { }
    }
    when right is {
        Option.some(value: r) => { rpos = r }
        Option.none => { }
    }
    if has_angle then {
        when right is {
            Option.none => { return Result.error(problem: mail_error("mail: missing '>' in address")) }
            Option.some(value: r) => { rpos = r }
        }
        if rpos <= lpos then {
            return Result.error(problem: mail_error("mail: malformed angle address"))
        }
        if strings.trim(stripped[from rpos + 1 until stripped.length()]).length() > 0 then {
            return Result.error(problem: mail_error("mail: trailing text after address"))
        }
        // A second top-level '<' before the closing '>' is malformed.
        when mail_find_top_level(stripped, '<', lpos + 1) is {
            Option.some(value: l2) => {
                if l2 < rpos then {
                    return Result.error(problem: mail_error("mail: malformed angle address"))
                }
            }
            Option.none => { }
        }
        let name_part = strings.trim(stripped[from 0 until lpos])
        let address_part = strings.trim(stripped[from lpos + 1 until rpos])
        let name_result = mail_decode_phrase(name_part)
        let mutable name = ""
        when name_result is {
            Result.ok(value: n) => { name = n }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let addr_result = mail_parse_addr_spec(address_part)
        let mutable addr = ""
        when addr_result is {
            Result.ok(value: a) => { addr = a }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        return Result.ok(value: MailAddress(name: name, address: addr))
    }
    when right is {
        Option.some(value: r) => { return Result.error(problem: mail_error("mail: missing '<' in address")) }
        Option.none => { }
    }
    let addr_result = mail_parse_addr_spec(trimmed)
    let mutable addr = ""
    when addr_result is {
        Result.ok(value: a) => { addr = a }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable name = ""
    when mail_trailing_comment(text) is {
        Option.some(value: c) => { name = c }
        Option.none => { }
    }
    return Result.ok(value: MailAddress(name: name, address: addr))
}

function mail_parse_address_list_flags(text: string, allow_groups: boolean) -> Result<[MailAddress], Error> {
    let mutable result: [MailAddress] = []
    let mutable rest = strings.trim(text)
    if rest.length() == 0 then {
        return Result.error(problem: mail_error("mail: empty address"))
    }
    let mutable keep_going = true
    while keep_going and rest.length() > 0 {
        rest = strings.trim(rest)
        while rest.length() > 0 and rest[0] == ',' {
            rest = strings.trim(rest[from 1 until rest.length()])
        }
        if rest.length() == 0 then { keep_going = false }
        else {
            when mail_find_group_colon(rest) is {
                Option.some(value: colon_pos) => {
                    if not allow_groups then {
                        return Result.error(problem: mail_error("mail: nested group in address"))
                    }
                    let group_name = strings.trim(rest[from 0 until colon_pos])
                    if group_name.length() == 0 then {
                        return Result.error(problem: mail_error("mail: empty group name"))
                    }
                    when mail_find_top_level(rest, ';', colon_pos + 1) is {
                        Option.none => {
                            return Result.error(problem: mail_error("mail: missing ';' in group"))
                        }
                        Option.some(value: semi_pos) => {
                            let body = strings.trim(rest[from colon_pos + 1 until semi_pos])
                            if body.length() > 0 then {
                                let members = mail_parse_address_list_flags(body, false)
                                when members is {
                                    Result.ok(value: list) => {
                                        let mutable k = 0
                                        while k < list.length() {
                                            result.push(list[k])
                                            k += 1
                                        }
                                    }
                                    Result.error(problem: e) => { return Result.error(problem: e) }
                                }
                            }
                            rest = rest[from semi_pos + 1 until rest.length()]
                            let tail = strings.trim(rest)
                            if tail.length() > 0 and tail[0] != ',' then {
                                return Result.error(problem: mail_error("mail: expected comma after group"))
                            }
                        }
                    }
                }
                Option.none => {
                    let comma_pos = mail_find_top_level(rest, ',', 0)
                    let mutable item = ""
                    let mutable have_comma = false
                    let mutable split_pos = 0
                    when comma_pos is {
                        Option.some(value: cp) => { have_comma = true; split_pos = cp }
                        Option.none => { }
                    }
                    if have_comma then {
                        item = strings.trim(rest[from 0 until split_pos])
                        rest = rest[from split_pos + 1 until rest.length()]
                    } else {
                        item = strings.trim(rest)
                        rest = ""
                    }
                    if item.length() > 0 then {
                        let parsed = mail_parse_address_inner(item)
                        when parsed is {
                            Result.ok(value: address) => { result.push(address) }
                            Result.error(problem: e) => { return Result.error(problem: e) }
                        }
                    }
                }
            }
        }
    }
    return Result.ok(value: result)
}

function mail_parse_address(text: string) -> Result<MailAddress, Error> {
    let trimmed = strings.trim(text)
    if trimmed.length() == 0 then {
        return Result.error(problem: mail_error("mail: empty address"))
    }
    when mail_find_group_colon(trimmed) is {
        Option.some(value: colon_pos) => {
            let group_name = strings.trim(trimmed[from 0 until colon_pos])
            if group_name.length() == 0 then {
                return Result.error(problem: mail_error("mail: empty group name"))
            }
            when mail_find_top_level(trimmed, ';', colon_pos + 1) is {
                Option.none => {
                    return Result.error(problem: mail_error("mail: missing ';' in group"))
                }
                Option.some(value: semi_pos) => {
                    if strings.trim(trimmed[from semi_pos + 1 until trimmed.length()]).length() > 0 then {
                        return Result.error(problem: mail_error("mail: trailing text after group"))
                    }
                    let body = strings.trim(trimmed[from colon_pos + 1 until semi_pos])
                    if body.length() == 0 then {
                        return Result.error(problem: mail_error("mail: empty group"))
                    }
                    let members = mail_parse_address_list_flags(body, false)
                    when members is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: list) => {
                            if list.length() == 0 then {
                                return Result.error(problem: mail_error("mail: empty group"))
                            }
                            if list.length() > 1 then {
                                return Result.error(problem: mail_error("mail: expected single address, got group"))
                            }
                            return Result.ok(value: list[0])
                        }
                    }
                }
            }
        }
        Option.none => { }
    }
    return mail_parse_address_inner(trimmed)
}

function mail_split_addresses(text: string) -> [string] {
    let mutable parts: [string] = []
    let mutable out = new_string_builder()
    let mutable i = 0
    let mutable in_quote = false
    let mutable escaped = false
    let mutable angle = 0
    let mutable paren = 0
    while i < text.length() {
        let ch = text[i]
        if escaped then {
            out.append_char(ch)
            escaped = false
        } else if in_quote then {
            out.append_char(ch)
            if ch == '\\' then { escaped = true }
            else if ch == '"' then { in_quote = false }
        } else if ch == '"' then {
            in_quote = true
            out.append_char(ch)
        } else if ch == '(' then {
            paren += 1
            out.append_char(ch)
        } else if ch == ')' then {
            if paren > 0 then { paren -= 1 }
            out.append_char(ch)
        } else if ch == '<' then {
            angle += 1
            out.append_char(ch)
        } else if ch == '>' then {
            if angle > 0 then { angle -= 1 }
            out.append_char(ch)
        } else if ch == ',' and angle == 0 and paren == 0 then {
            parts.push(strings.trim(out.to_string()))
            out = new_string_builder()
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    let tail = strings.trim(out.to_string())
    if tail.length() > 0 or parts.length() == 0 then {
        parts.push(tail)
    }
    return parts
}

function mail_parse_address_list(text: string) -> Result<[MailAddress], Error> {
    return mail_parse_address_list_flags(text, true)
}

function mail_parser_decode_name(decoder: Option<MimeWordDecoder>, address: MailAddress) -> Result<MailAddress, Error> {
    when decoder is {
        Option.some(value: word_decoder) => {
            let decoded = mime.word_decoder_decode_header(word_decoder, address.name)
            when decoded is {
                Result.ok(value: name) => {
                    return Result.ok(value: MailAddress(name: name, address: address.address))
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Option.none => { }
    }
    return Result.ok(value: address)
}

function mail_address_parser_parse(parser: MailAddressParser, text: string) -> Result<MailAddress, Error> {
    let parsed = mail_parse_address(text)
    when parsed is {
        Result.ok(value: address) => { return mail_parser_decode_name(parser.word_decoder, address) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function mail_address_parser_parse_list(parser: MailAddressParser, text: string) -> Result<[MailAddress], Error> {
    let parsed = mail_parse_address_list(text)
    when parsed is {
        Result.ok(value: addresses) => {
            let mutable result: [MailAddress] = []
            let mutable i = 0
            while i < addresses.length() {
                let decoded = mail_parser_decode_name(parser.word_decoder, addresses[i])
                when decoded is {
                    Result.ok(value: address) => { result.push(address) }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                i += 1
            }
            return Result.ok(value: result)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function mail_header_new() -> MailHeader {
    let mutable empty: [MailHeaderField] = []
    return MailHeader(entries: empty)
}

function mail_header_add(mutable header: MailHeader, key: string, value: string) {
    header.entries.push(MailHeaderField(key: key, value: value))
}

function mail_header_get(header: MailHeader, key: string) -> string {
    let wanted = strings.to_lower(key)
    let mutable i = 0
    while i < header.entries.length() {
        if strings.to_lower(header.entries[i].key) == wanted then {
            return header.entries[i].value
        }
        i += 1
    }
    return ""
}

function mail_header_values(header: MailHeader, key: string) -> [string] {
    let mutable values: [string] = []
    let wanted = strings.to_lower(key)
    let mutable i = 0
    while i < header.entries.length() {
        if strings.to_lower(header.entries[i].key) == wanted then {
            values.push(header.entries[i].value)
        }
        i += 1
    }
    return values
}

function mail_header_has(header: MailHeader, key: string) -> boolean {
    let wanted = strings.to_lower(key)
    let mutable i = 0
    while i < header.entries.length() {
        if strings.to_lower(header.entries[i].key) == wanted then { return true }
        i += 1
    }
    return false
}

function mail_header_address_list(header: MailHeader, key: string) -> Result<[MailAddress], Error> {
    if not mail_header_has(header, key) then {
        return Result.error(problem: mail_header_not_present(key))
    }
    let value = mail_header_get(header, key)
    if value.length() == 0 then {
        return Result.error(problem: mail_header_not_present(key))
    }
    when mail_parse_address_list(value) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: addresses) => {
            let mutable result: [MailAddress] = []
            let mutable i = 0
            while i < addresses.length() {
                let address = addresses[i]
                if strings.contains(address.name, "=?") then {
                    when mime.decode_word(address.name) is {
                        Result.ok(value: decoded_name) => {
                            result.push(MailAddress(name: decoded_name, address: address.address))
                        }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                } else {
                    result.push(address)
                }
                i += 1
            }
            return Result.ok(value: result)
        }
    }
}

function mail_header_date(header: MailHeader, key: string) -> Result<string, Error> {
    if not mail_header_has(header, key) then {
        return Result.error(problem: mail_header_not_present(key))
    }
    let value = mail_header_get(header, key)
    if value.length() == 0 then {
        return Result.error(problem: mail_header_not_present(key))
    }
    return mail_parse_date(value)
}

function mail_month_number(name: string) -> integer {
    let lower = strings.to_lower(name)
    if lower == "jan" then { return 1 }
    if lower == "feb" then { return 2 }
    if lower == "mar" then { return 3 }
    if lower == "apr" then { return 4 }
    if lower == "may" then { return 5 }
    if lower == "jun" then { return 6 }
    if lower == "jul" then { return 7 }
    if lower == "aug" then { return 8 }
    if lower == "sep" then { return 9 }
    if lower == "oct" then { return 10 }
    if lower == "nov" then { return 11 }
    if lower == "dec" then { return 12 }
    return 0
}

function mail_two_digits(value: integer) -> string {
    if value < 10 then { return "0" + string(value) }
    return string(value)
}

function mail_four_digits(value: integer) -> string {
    if value < 10 then { return "000" + string(value) }
    if value < 100 then { return "00" + string(value) }
    if value < 1000 then { return "0" + string(value) }
    return string(value)
}

function mail_parse_uint(text: string) -> Result<integer, Error> {
    return mail_parse_digits(text)
}

function mail_is_three_letters(text: string) -> boolean {
    if text.length() != 3 then { return false }
    let mutable i = 0
    while i < 3 {
        if not mail_is_letter(text[i]) then { return false }
        i += 1
    }
    return true
}

function mail_zone_offset(zone: string) -> Result<string, Error> {
    let upper = strings.to_upper(zone)
    if upper == "UT" or upper == "UTC" or upper == "GMT" or upper == "Z" then { return Result.ok(value: "+00:00") }
    if upper == "EST" then { return Result.ok(value: "-05:00") }
    if upper == "EDT" then { return Result.ok(value: "-04:00") }
    if upper == "CST" then { return Result.ok(value: "-06:00") }
    if upper == "CDT" then { return Result.ok(value: "-05:00") }
    if upper == "MST" then { return Result.ok(value: "-07:00") }
    if upper == "MDT" then { return Result.ok(value: "-06:00") }
    if upper == "PST" then { return Result.ok(value: "-08:00") }
    if upper == "PDT" then { return Result.ok(value: "-07:00") }
    if zone.length() == 5 and (zone[0] == '+' or zone[0] == '-') then {
        let hh_result = mail_parse_digits(zone[from 1 until 3])
        let mm_result = mail_parse_digits(zone[from 3 until 5])
        when hh_result is {
            Result.ok(value: hh) => {
                when mm_result is {
                    Result.ok(value: mm) => {
                        if hh > 23 or mm > 59 then {
                            return Result.error(problem: mail_error("mail: invalid timezone offset"))
                        }
                        return Result.ok(value: string(zone[0]) + mail_two_digits(hh) + ":" + mail_two_digits(mm))
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if mail_is_three_letters(zone) then {
        // RFC 5322 obsolete zone names are accepted as UTC when unknown.
        return Result.ok(value: "+00:00")
    }
    return Result.error(problem: mail_error("mail: unknown timezone: " + zone))
}

function mail_leap_year(year: integer) -> boolean {
    if year % 4 != 0 then { return false }
    if year % 100 == 0 and year % 400 != 0 then { return false }
    return true
}

function mail_days_in_month(year: integer, month: integer) -> integer {
    if month == 2 then {
        if mail_leap_year(year) then { return 29 }
        return 28
    }
    if month == 4 or month == 6 or month == 9 or month == 11 then { return 30 }
    return 31
}

function mail_weekday_number(name: string) -> integer {
    let lower = strings.to_lower(name)
    if lower == "sun" then { return 0 }
    if lower == "mon" then { return 1 }
    if lower == "tue" then { return 2 }
    if lower == "wed" then { return 3 }
    if lower == "thu" then { return 4 }
    if lower == "fri" then { return 5 }
    if lower == "sat" then { return 6 }
    return -1
}

function mail_parse_date(text: string) -> Result<string, Error> {
    let crlf_normalized = strings.replace(text, "\r\n", "")
    if strings.contains(crlf_normalized, "\r") or strings.contains(crlf_normalized, "\n") then {
        return Result.error(problem: mail_error("mail: invalid newline in date"))
    }
    let stripped_result = mail_strip_comments(crlf_normalized)
    let mutable stripped_text = ""
    when stripped_result is {
        Result.ok(value: st) => { stripped_text = st }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let trimmed = strings.trim(stripped_text)
    if trimmed.length() == 0 then {
        return Result.error(problem: mail_error("mail: empty date"))
    }
    let mutable rest = trimmed
    let comma = strings.find(trimmed, ",")
    when comma is {
        Option.some(value: pos) => {
            let weekday = strings.trim(trimmed[from 0 until pos])
            if mail_weekday_number(weekday) < 0 then {
                return Result.error(problem: mail_error("mail: invalid weekday in date: " + weekday))
            }
            rest = strings.trim(trimmed[from pos + 1 until trimmed.length()])
        }
        Option.none => { }
    }
    let fields = strings.fields(rest)
    if fields.length() < 4 then {
        return Result.error(problem: mail_error("mail: malformed date: " + text))
    }
    if fields.length() > 5 then {
        return Result.error(problem: mail_error("mail: trailing tokens in date"))
    }
    if fields[0].length() == 0 or fields[0].length() > 2 then {
        return Result.error(problem: mail_error("mail: invalid day in date"))
    }
    let day_result = mail_parse_digits(fields[0])
    let mutable day = 0
    when day_result is {
        Result.ok(value: d) => { day = d }
        Result.error(problem: e) => { return Result.error(problem: mail_error("mail: invalid day in date")) }
    }
    if day < 1 or day > 31 then {
        return Result.error(problem: mail_error("mail: invalid day in date"))
    }
    let month = mail_month_number(fields[1])
    if month == 0 then {
        return Result.error(problem: mail_error("mail: invalid month in date"))
    }
    if fields[2].length() < 2 or fields[2].length() > 4 then {
        return Result.error(problem: mail_error("mail: invalid year in date"))
    }
    let year_result = mail_parse_digits(fields[2])
    let mutable year = 0
    when year_result is {
        Result.ok(value: y) => { year = y }
        Result.error(problem: e) => { return Result.error(problem: mail_error("mail: invalid year in date")) }
    }
    if fields[2].length() == 2 then {
        if year < 69 then { year += 2000 } else { year += 1900 }
    } else if fields[2].length() == 3 then {
        year += 1900
    }
    if year < 1 or year > 9999 then {
        return Result.error(problem: mail_error("mail: invalid year in date"))
    }
    if day > mail_days_in_month(year, month) then {
        return Result.error(problem: mail_error("mail: invalid day for month in date"))
    }
    let time_parts = strings.split(fields[3], ":")
    if time_parts.length() < 2 or time_parts.length() > 3 then {
        return Result.error(problem: mail_error("mail: invalid time in date"))
    }
    let mutable part_index = 0
    while part_index < time_parts.length() {
        if time_parts[part_index].length() == 0 or time_parts[part_index].length() > 2 then {
            return Result.error(problem: mail_error("mail: invalid time in date"))
        }
        part_index += 1
    }
    let hour_result = mail_parse_digits(time_parts[0])
    let minute_result = mail_parse_digits(time_parts[1])
    let mutable hour = 0
    let mutable minute = 0
    let mutable second = 0
    when hour_result is {
        Result.ok(value: h) => { hour = h }
        Result.error(problem: e) => { return Result.error(problem: mail_error("mail: invalid time in date")) }
    }
    when minute_result is {
        Result.ok(value: m) => { minute = m }
        Result.error(problem: e) => { return Result.error(problem: mail_error("mail: invalid time in date")) }
    }
    if time_parts.length() == 3 then {
        let second_result = mail_parse_digits(time_parts[2])
        when second_result is {
            Result.ok(value: ss) => { second = ss }
            Result.error(problem: e) => { return Result.error(problem: mail_error("mail: invalid time in date")) }
        }
    }
    if hour > 23 or minute > 59 or second > 60 then {
        return Result.error(problem: mail_error("mail: invalid time in date"))
    }
    let mutable offset = "+00:00"
    if fields.length() == 5 then {
        let zone_result = mail_zone_offset(fields[4])
        when zone_result is {
            Result.ok(value: z) => { offset = z }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: mail_four_digits(year) + "-" + mail_two_digits(month) + "-" + mail_two_digits(day) + "T" + mail_two_digits(hour) + ":" + mail_two_digits(minute) + ":" + mail_two_digits(second) + offset)
}

function mail_byte_at(data: Bytes, index: integer) -> integer {
    when bytes.get(data, index) is {
        Option.some(value: b) => { return b }
        Option.none => { return -1 }
    }
}

function mail_split_header_bytes(data: Bytes) -> (integer, integer) {
    let total = bytes.length(data)
    let mutable pos = 0
    let mutable header_end = total
    let mutable body_start = total
    let mutable done = false
    while pos < total and not done {
        let mutable lf = -1
        let mutable j = pos
        while j < total and lf < 0 {
            if mail_byte_at(data, j) == 10 then { lf = j }
            j += 1
        }
        if lf < 0 then {
            header_end = total
            body_start = total
            done = true
        } else {
            let mutable content_end = lf
            if content_end > pos and mail_byte_at(data, content_end - 1) == 13 then {
                content_end -= 1
            }
            if content_end == pos then {
                header_end = pos
                body_start = lf + 1
                done = true
            } else {
                pos = lf + 1
            }
        }
    }
    return (header_end, body_start)
}

function mail_read_message(data: Bytes) -> Result<MailMessage, Error> {
    let split = mail_split_header_bytes(data)
    let (header_end, body_start) = split
    let head_bytes = bytes.slice(data, 0, header_end)
    let decoded = bytes.to_string(head_bytes)
    let mutable header_text = ""
    when decoded is {
        Result.ok(value: s) => { header_text = s }
        Result.error(problem: e) => { return Result.error(problem: mail_error("mail: message header is not valid UTF-8 text")) }
    }
    let mutable header = mail_header_new()
    if header_text.length() > 0 then {
        let raw_lines = strings.split(header_text, "\n")
        let mutable i = 0
        while i < raw_lines.length() {
            let mutable line = raw_lines[i]
            if line.length() > 0 and line[line.length() - 1] == '\r' then {
                line = line[from 0 until line.length() - 1]
            }
            if line.length() == 0 and i == raw_lines.length() - 1 then {
                // trailing LF of the last header line
            } else if line.length() > 0 and (line[0] == ' ' or line[0] == '\t') then {
                if header.entries.length() == 0 then {
                    return Result.error(problem: mail_error("mail: malformed header: continuation without header"))
                }
                let last_index = header.entries.length() - 1
                let continued = strings.trim(line)
                let old = header.entries[last_index].value
                let mutable merged = old
                if continued.length() > 0 then {
                    if old.length() == 0 then { merged = continued }
                    else { merged = old + " " + continued }
                }
                header.entries[last_index] = MailHeaderField(key: header.entries[last_index].key, value: merged)
            } else {
                let colon = strings.find(line, ":")
                when colon is {
                    Option.some(value: pos) => {
                        let key = strings.trim(line[from 0 until pos])
                        if key.length() == 0 then {
                            return Result.error(problem: mail_error("mail: malformed header: empty key"))
                        }
                        let value = strings.trim(line[from pos + 1 until line.length()])
                        header.entries.push(MailHeaderField(key: key, value: value))
                    }
                    Option.none => {
                        return Result.error(problem: mail_error("mail: malformed header line: " + line))
                    }
                }
            }
            i += 1
        }
    }
    let body = bytes.slice(data, body_start, bytes.length(data))
    return Result.ok(value: MailMessage(header: header, body: body))
}

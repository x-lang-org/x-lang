// X standard library: Zig source helper primitives (module zigsrc)
//
// Genuine implementations of the small, self-contained helpers exposed by
// std.zig and std.SemanticVersion: identifier/primitive predicates, Zig
// string/character escaping and literal parsing, numeric literal parsing,
// source line/column lookup, build-id hex encoding and semantic-version
// parsing, formatting and ordering.

module zigsrc

import bytes
import errors
import format
import hex
import parse
import strings
import unicode

record SemVer {
    major: integer,
    minor: integer,
    patch: integer,
    prerelease: string,
    build: string,
}

record SemVerRange {
    minimum: SemVer,
    maximum: SemVer,
    has_minimum: boolean,
    has_maximum: boolean,
}

function zigsrc_invalid(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function zigsrc_is_ascii_digit(ch: character) -> boolean {
    let code = ch as integer
    return code >= 48 and code <= 57
}

function zigsrc_is_ident_start(ch: character) -> boolean {
    let code = ch as integer
    return (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code == 95
}

function zigsrc_is_ident_continue(ch: character) -> boolean {
    return zigsrc_is_ident_start(ch) or zigsrc_is_ascii_digit(ch)
}

function zigsrc_is_keyword(text: string) -> boolean {
    let keywords = ["addrspace", "align", "allowzero", "and", "anyframe", "anytype", "asm", "async", "await", "break", "callconv", "catch", "comptime", "const", "continue", "defer", "else", "enum", "errdefer", "error", "export", "extern", "fn", "for", "if", "inline", "linksection", "noalias", "noinline", "nosuspend", "opaque", "or", "orelse", "packed", "pub", "resume", "return", "struct", "suspend", "switch", "test", "threadlocal", "try", "union", "unreachable", "usingnamespace", "var", "volatile", "while"]
    let mutable i = 0
    while i < keywords.length() {
        if text == keywords[i] then {
            return true
        }
        i += 1
    }
    return false
}

function zigsrc_is_int_name(text: string, prefix: character) -> boolean {
    let length = text.length()
    if length < 2 then {
        return false
    }
    if text[0] != prefix then {
        return false
    }
    let mutable i = 1
    while i < length {
        if not zigsrc_is_ascii_digit(text[i]) then {
            return false
        }
        i += 1
    }
    let digits = text[from 1 until length]
    let parsed = parse.integer(digits, 10, false)
    let mutable value = 0
    when parsed is {
        Result.ok(value: v) => { value = v }
        Result.error(problem: e) => { return false }
    }
    return value <= 65535
}

function zigsrc_is_primitive(name: string) -> boolean {
    let names = ["anyerror", "anyframe", "anyopaque", "bool", "c_char", "c_int", "c_long", "c_longdouble", "c_longlong", "c_short", "c_uint", "c_ulong", "c_ulonglong", "c_ushort", "comptime_bool", "comptime_float", "comptime_int", "f128", "f16", "f32", "f64", "f80", "isize", "noreturn", "type", "usize", "void"]
    let mutable i = 0
    while i < names.length() {
        if name == names[i] then {
            return true
        }
        i += 1
    }
    if zigsrc_is_int_name(name, 'i') or zigsrc_is_int_name(name, 'u') then {
        return true
    }
    return false
}

function zigsrc_primitives_names() -> [string] {
    let mutable out: [string] = ["anyerror", "anyframe", "anyopaque", "bool", "c_char", "c_int", "c_long", "c_longdouble", "c_longlong", "c_short", "c_uint", "c_ulong", "c_ulonglong", "c_ushort", "comptime_bool", "comptime_float", "comptime_int", "f128", "f16", "f32", "f64", "f80", "isize", "noreturn", "type", "usize", "void"]
    let mutable i = 0
    while i < 128 {
        out.push("i" + format.integer(i))
        out.push("u" + format.integer(i))
        i += 1
    }
    return out
}

function zigsrc_is_valid_id(text: string) -> boolean {
    let length = text.length()
    if length == 0 then {
        return false
    }
    if not zigsrc_is_ident_start(text[0]) then {
        return false
    }
    let mutable i = 1
    while i < length {
        if not zigsrc_is_ident_continue(text[i]) then {
            return false
        }
        i += 1
    }
    if zigsrc_is_keyword(text) then {
        return false
    }
    if zigsrc_is_primitive(text) then {
        return false
    }
    return true
}

function zigsrc_is_underscore(text: string) -> boolean {
    return text == "_"
}

function zigsrc_is_up_dir(text: string) -> boolean {
    if text == ".." then {
        return true
    }
    if strings.starts_with(text, "../") or strings.starts_with(text, "..\\") then {
        return true
    }
    return false
}

// ---------------------------------------------------------------------------
// Escaping and literal parsing.

function zigsrc_hex_digit_char(value: integer, uppercase: boolean) -> character {
    let code = hex.digit_code(value, uppercase)
    return code as character
}

function zigsrc_pad2(value: integer) -> string {
    if value < 16 then {
        return "0" + format.integer(value, 16)
    }
    return format.integer(value, 16)
}

function zigsrc_char_from_code(code: integer) -> string {
    let converted = unicode.from_code(code)
    let mutable out = new_string_builder()
    when converted is {
        Option.some(value: ch) => { out.append_char(ch) }
        Option.none => { }
    }
    return out.to_string()
}

function zigsrc_append_char(mutable out: StringBuilder, ch: character) {
    out.append_char(ch)
}

function zigsrc_escape_char(ch: character) -> string {
    let code = ch as integer
    if code == 10 then { return "\\n" }
    if code == 13 then { return "\\r" }
    if code == 9 then { return "\\t" }
    if code == 92 then { return "\\\\" }
    if code == 39 then { return "\\'" }
    if code == 34 then { return "\\\"" }
    if code >= 32 and code <= 126 then {
        let mutable out = new_string_builder()
        out.append_char(ch)
        return out.to_string()
    }
    if code <= 255 then {
        return "\\x" + zigsrc_pad2(code)
    }
    return "\\u{" + format.integer(code, 16) + "}"
}

function zigsrc_string_escape(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        out.append(strings_clone_escape(text[i]))
        i += 1
    }
    return out.to_string()
}

function strings_clone_escape(ch: character) -> string {
    return zigsrc_escape_char(ch)
}

function zigsrc_fmt_char(ch: character, in_string: boolean = false) -> string {
    let code = ch as integer
    if in_string and code == 34 then {
        return "\""
    }
    return zigsrc_escape_char(ch)
}

function zigsrc_hex_value(ch: character) -> integer {
    let code = ch as integer
    if code >= 48 and code <= 57 then { return code - 48 }
    if code >= 97 and code <= 102 then { return code - 87 }
    if code >= 65 and code <= 70 then { return code - 55 }
    return -1
}

// Parses the escape body following a backslash at text[position] and returns
// (code point, next position).  Returns -1 as code point on malformed input.
function zigsrc_parse_escape_at(text: string, position: integer) -> (integer, integer) {
    let length = text.length()
    if position >= length then {
        return (-1, position)
    }
    let ch = text[position]
    if ch == 'n' then { return (10, position + 1) }
    if ch == 'r' then { return (13, position + 1) }
    if ch == 't' then { return (9, position + 1) }
    if ch == '\\' then { return (92, position + 1) }
    if ch == '\'' then { return (39, position + 1) }
    if ch == '"' then { return (34, position + 1) }
    if ch == 'x' then {
        if position + 2 >= length then {
            return (-1, position)
        }
        let high = zigsrc_hex_value(text[position + 1])
        let low = zigsrc_hex_value(text[position + 2])
        if high < 0 or low < 0 then {
            return (-1, position)
        }
        return (high * 16 + low, position + 3)
    }
    if ch == 'u' then {
        if position + 1 >= length or text[position + 1] != '{' then {
            return (-1, position)
        }
        let mutable cursor = position + 2
        let mutable value = 0
        let mutable digits = 0
        let mutable valid = true
        while cursor < length and text[cursor] != '}' {
            let digit = zigsrc_hex_value(text[cursor])
            if digit < 0 then {
                valid = false
                cursor = length
            } else {
                value = value * 16 + digit
                digits += 1
                cursor += 1
            }
        }
        if not valid or cursor >= length or digits == 0 then {
            return (-1, position)
        }
        return (value, cursor + 1)
    }
    return (-1, position)
}

function zigsrc_parse_string_literal(text: string) -> Result<string, Error> {
    let length = text.length()
    if length < 2 then {
        return Result.error(problem: zigsrc_invalid("zigsrc: string literal too short"))
    }
    if text[0] != '"' or text[length - 1] != '"' then {
        return Result.error(problem: zigsrc_invalid("zigsrc: string literal must be double-quoted"))
    }
    let mutable out = new_string_builder()
    let mutable i = 1
    let end = length - 1
    while i < end {
        let ch = text[i]
        if ch == '\\' then {
            let (code, next) = zigsrc_parse_escape_at(text, i + 1)
            if code < 0 then {
                return Result.error(problem: zigsrc_invalid("zigsrc: invalid escape sequence"))
            }
            let converted = unicode.from_code(code)
            when converted is {
                Option.some(value: character_value) => { out.append_char(character_value) }
                Option.none => { return Result.error(problem: zigsrc_invalid("zigsrc: invalid code point")) }
            }
            i = next
        } else if ch == '"' then {
            return Result.error(problem: zigsrc_invalid("zigsrc: unescaped quote in string literal"))
        } else {
            out.append_char(ch)
            i += 1
        }
    }
    return Result.ok(value: out.to_string())
}

function zigsrc_string_literal_parse_alloc(text: string) -> Result<string, Error> {
    return zigsrc_parse_string_literal(text)
}

function zigsrc_parse_char_literal(text: string) -> Result<character, Error> {
    let length = text.length()
    if length < 3 then {
        return Result.error(problem: zigsrc_invalid("zigsrc: character literal too short"))
    }
    if text[0] != '\'' or text[length - 1] != '\'' then {
        return Result.error(problem: zigsrc_invalid("zigsrc: character literal must be single-quoted"))
    }
    if text[1] != '\\' then {
        if length != 3 then {
            return Result.error(problem: zigsrc_invalid("zigsrc: character literal must contain one scalar"))
        }
        return Result.ok(value: text[1])
    }
    let (code, next) = zigsrc_parse_escape_at(text, 2)
    if code < 0 or next != length - 1 then {
        return Result.error(problem: zigsrc_invalid("zigsrc: invalid character escape"))
    }
    let converted = unicode.from_code(code)
    when converted is {
        Option.some(value: ch) => { return Result.ok(value: ch) }
        Option.none => { }
    }
    return Result.error(problem: zigsrc_invalid("zigsrc: invalid code point"))
}

// ---------------------------------------------------------------------------
// Numeric literals.

function zigsrc_strip_underscores(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        if text[i] != '_' then {
            out.append_char(text[i])
        }
        i += 1
    }
    return out.to_string()
}

function zigsrc_parse_number_literal(text: string) -> Result<integer, Error> {
    if text.length() == 0 then {
        return Result.error(problem: zigsrc_invalid("zigsrc: empty number literal"))
    }
    let cleaned = zigsrc_strip_underscores(text)
    if cleaned.length() == 0 then {
        return Result.error(problem: zigsrc_invalid("zigsrc: empty number literal"))
    }
    let mutable base = 10
    let mutable digits = cleaned
    if cleaned.length() >= 2 and cleaned[0] == '0' then {
        if cleaned[1] == 'x' or cleaned[1] == 'X' then {
            base = 16
            digits = cleaned[from 2 until cleaned.length()]
        } else if cleaned[1] == 'o' or cleaned[1] == 'O' then {
            base = 8
            digits = cleaned[from 2 until cleaned.length()]
        } else if cleaned[1] == 'b' or cleaned[1] == 'B' then {
            base = 2
            digits = cleaned[from 2 until cleaned.length()]
        }
    }
    return parse.integer(digits, base, false)
}

function zigsrc_parse_float_literal(text: string) -> Result<float, Error> {
    let cleaned = zigsrc_strip_underscores(text)
    return parse.float(cleaned, false)
}

// ---------------------------------------------------------------------------
// Source positions.

function zigsrc_find_line_column(text: string, offset: integer) -> (integer, integer) {
    let mutable line = 1
    let mutable column = 1
    let limit = zigsrc_min_int(offset, text.length())
    let mutable i = 0
    while i < limit {
        if (text[i] as integer) == 10 then {
            line += 1
            column = 1
        } else {
            column += 1
        }
        i += 1
    }
    return (line, column)
}

function zigsrc_min_int(a: integer, b: integer) -> integer {
    if a < b then { return a }
    return b
}

function zigsrc_line_delta(text: string, start_offset: integer, end_offset: integer) -> integer {
    let start = zigsrc_min_int(start_offset, text.length())
    let end = zigsrc_min_int(end_offset, text.length())
    let mutable lines = 0
    let mutable i = start
    while i < end {
        if (text[i] as integer) == 10 then {
            lines += 1
        }
        i += 1
    }
    return lines
}

// ---------------------------------------------------------------------------
// Build identifiers (20-byte hashes).

function zigsrc_build_id_parse(text: string) -> Result<Bytes, Error> {
    let decoded = hex.decode(text)
    when decoded is {
        Result.ok(value: data) => {
            if bytes.length(data) != 20 then {
                return Result.error(problem: zigsrc_invalid("zigsrc: build id must be 20 bytes"))
            }
            return Result.ok(value: data)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: zigsrc_invalid("zigsrc: invalid build id"))
}

function zigsrc_build_id_init_hex_string(text: string) -> Result<Bytes, Error> {
    return zigsrc_build_id_parse(text)
}

function zigsrc_build_id_format(id: Bytes) -> string {
    return hex.encode(id, false)
}

function zigsrc_build_id_eql(a: Bytes, b: Bytes) -> boolean {
    return bytes.equal(a, b)
}

// ---------------------------------------------------------------------------
// Semantic versions.

function zigsrc_all_digits(text: string) -> boolean {
    if text.length() == 0 then { return false }
    let mutable i = 0
    while i < text.length() {
        if not zigsrc_is_ascii_digit(text[i]) then {
            return false
        }
        i += 1
    }
    return true
}

function zigsrc_parse_uint_part(text: string) -> Result<integer, Error> {
    if not zigsrc_all_digits(text) then {
        return Result.error(problem: zigsrc_invalid("zigsrc: invalid version component"))
    }
    if text.length() > 1 and text[0] == '0' then {
        return Result.error(problem: zigsrc_invalid("zigsrc: invalid leading zero in version component"))
    }
    return parse.integer(text, 10, false)
}
function zigsrc_is_semver_ident_char(ch: character) -> boolean {
    let c = ch as integer
    return (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 45
}
function zigsrc_semver_validate_identifiers(text: string, numeric: boolean) -> Result<boolean, Error> {
    let parts = strings.split(text, ".")
    let mutable i = 0
    while i < parts.length() {
        let part = parts[i]
        if part.length() == 0 then {
            return Result.error(problem: zigsrc_invalid("zigsrc: empty version identifier"))
        }
        let mutable j = 0
        let mutable all_digits = true
        while j < part.length() {
            let ch = part[j]
            if not zigsrc_is_semver_ident_char(ch) then {
                return Result.error(problem: zigsrc_invalid("zigsrc: invalid character in version identifier"))
            }
            if not zigsrc_is_ascii_digit(ch) then { all_digits = false }
            j = j + 1
        }
        if numeric and all_digits then {
            let r = zigsrc_parse_uint_part(part)
            when r is {
                Result.ok(value: v) => { let ignored = v }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        i = i + 1
    }
    return Result.ok(value: true)
}

function zigsrc_semver_parse(text: string) -> Result<SemVer, Error> {
    if text.length() == 0 then {
        return Result.error(problem: zigsrc_invalid("zigsrc: empty version"))
    }
    let mutable extra_index = -1
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        if ch == '-' or ch == '+' then {
            extra_index = i
            i = text.length()
        } else {
            i = i + 1
        }
    }
    let mutable required = text
    if extra_index >= 0 then { required = text[from 0 until extra_index] }
    let parts = strings.split(required, ".")
    if parts.length() != 3 then {
        return Result.error(problem: zigsrc_invalid("zigsrc: version must have major.minor.patch"))
    }
    let major_result = zigsrc_parse_uint_part(parts[0])
    let minor_result = zigsrc_parse_uint_part(parts[1])
    let patch_result = zigsrc_parse_uint_part(parts[2])
    let mutable major = 0
    let mutable minor = 0
    let mutable patch = 0
    when major_result is {
        Result.ok(value: v) => { major = v }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when minor_result is {
        Result.ok(value: v) => { minor = v }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when patch_result is {
        Result.ok(value: v) => { patch = v }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable prerelease = ""
    let mutable build = ""
    if extra_index >= 0 then {
        let extra = text[from extra_index until text.length()]
        if extra[0] == '-' then {
            let mutable build_pos = -1
            let mutable j = 1
            while j < extra.length() {
                if extra[j] == '+' then {
                    build_pos = j
                    j = extra.length()
                } else {
                    j = j + 1
                }
            }
            if build_pos >= 0 then {
                prerelease = extra[from 1 until build_pos]
                build = extra[from build_pos + 1 until extra.length()]
            } else {
                prerelease = extra[from 1 until extra.length()]
            }
        } else {
            build = extra[from 1 until extra.length()]
        }
    }
    if prerelease.length() > 0 or (extra_index >= 0 and text[from extra_index until extra_index + 1] == "-") then {
        let pr = zigsrc_semver_validate_identifiers(prerelease, true)
        when pr is {
            Result.ok(value: v) => { let ignored = v }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if build.length() > 0 or (extra_index >= 0 and strings.find(text, "+") != Option.none) then {
        let br = zigsrc_semver_validate_identifiers(build, false)
        when br is {
            Result.ok(value: v) => { let ignored = v }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: SemVer(major: major, minor: minor, patch: patch, prerelease: prerelease, build: build))
}

function zigsrc_semver_format(version: SemVer) -> string {
    let mutable out = format.integer(version.major) + "." + format.integer(version.minor) + "." + format.integer(version.patch)
    if version.prerelease.length() > 0 then {
        out = out + "-" + version.prerelease
    }
    if version.build.length() > 0 then {
        out = out + "+" + version.build
    }
    return out
}

function zigsrc_cmp_integer(a: integer, b: integer) -> integer {
    if a < b then { return -1 }
    if a > b then { return 1 }
    return 0
}

function zigsrc_prerelease_compare(a: string, b: string) -> integer {
    if a == b then { return 0 }
    if a.length() == 0 then { return 1 }
    if b.length() == 0 then { return -1 }
    let left = strings.split(a, ".")
    let right = strings.split(b, ".")
    let count = zigsrc_min_int(left.length(), right.length())
    let mutable i = 0
    while i < count {
        let x = left[i]
        let y = right[i]
        let x_num = zigsrc_all_digits(x)
        let y_num = zigsrc_all_digits(y)
        if x_num and y_num then {
            let nx = parse.integer(x, 10, false)
            let ny = parse.integer(y, 10, false)
            let mutable vx = 0
            let mutable vy = 0
            when nx is {
                Result.ok(value: value) => { vx = value }
                Result.error(problem: ignored) => { }
            }
            when ny is {
                Result.ok(value: value) => { vy = value }
                Result.error(problem: ignored) => { }
            }
            let order = zigsrc_cmp_integer(vx, vy)
            if order != 0 then { return order }
        } else if x_num then {
            return -1
        } else if y_num then {
            return 1
        } else {
            let order = strings.compare(x, y)
            if order != 0 then { return order }
        }
        i += 1
    }
    return zigsrc_cmp_integer(left.length(), right.length())
}

function zigsrc_semver_order(a: SemVer, b: SemVer) -> integer {
    let major_order = zigsrc_cmp_integer(a.major, b.major)
    if major_order != 0 then { return major_order }
    let minor_order = zigsrc_cmp_integer(a.minor, b.minor)
    if minor_order != 0 then { return minor_order }
    let patch_order = zigsrc_cmp_integer(a.patch, b.patch)
    if patch_order != 0 then { return patch_order }
    return zigsrc_prerelease_compare(a.prerelease, b.prerelease)
}

function zigsrc_semver_range_includes_version(range: SemVerRange, version: SemVer) -> boolean {
    if range.has_minimum and zigsrc_semver_order(version, range.minimum) < 0 then {
        return false
    }
    if range.has_maximum and zigsrc_semver_order(version, range.maximum) > 0 then {
        return false
    }
    return true
}

function zigsrc_semver_range_is_at_least(range: SemVerRange, version: SemVer) -> boolean {
    if not range.has_minimum then {
        return true
    }
    return zigsrc_semver_order(version, range.minimum) >= 0
}

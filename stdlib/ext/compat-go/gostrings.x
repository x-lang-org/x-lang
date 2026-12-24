// X standard library: Go strings package compatibility helpers (module gostrings)
//
// Complements the core strings module with the remaining Go strings types
// and helpers: Builder method wrappers over StringBuilder, a real string
// Reader with seek/unread/runes, Replacer, and SpecialCase-aware case
// conversion using unicode_casetables.

module gostrings

import bytes
import errors
import strings
import unicode_casetables

record GoStringReader {
    data: Bytes,
    index: integer,
    prev_rune_size: integer,
}

record GoStringReplacer {
    pairs: [string],
}

function gostrings_new_reader(s: string) -> GoStringReader {
    return GoStringReader(data: bytes.from_string(s), index: 0, prev_rune_size: 0)
}

function gostrings_reader_len(r: GoStringReader) -> integer {
    let remaining = bytes.length(r.data) - r.index
    if remaining < 0 then { return 0 }
    return remaining
}

function gostrings_reader_size(r: GoStringReader) -> integer {
    return bytes.length(r.data)
}

// Returns the largest offset ≤ offset that starts a UTF-8 scalar boundary.
function gostrings_reader_boundary(data: Bytes, offset: integer) -> integer {
    let total = bytes.length(data)
    if offset <= 0 then { return 0 }
    if offset >= total then { return total }
    let mutable pos = offset
    while pos > 0 and (_runtime_bytes_get(data, pos) & 192) == 128 {
        pos -= 1
    }
    return pos
}

function gostrings_reader_read(mutable r: GoStringReader, count: integer) -> string {
    if count <= 0 then { return "" }
    let available = gostrings_reader_len(r)
    let mutable take = count
    if take > available then { take = available }
    if take <= 0 then { return "" }
    // X strings hold valid UTF-8 only; clamp a request that ends inside a
    // multi-byte scalar to the preceding scalar boundary.
    let mutable end = r.index + take
    while end > r.index and end < bytes.length(r.data) and (_runtime_bytes_get(r.data, end) & 192) == 128 {
        end -= 1
    }
    if end < r.index then { end = r.index }
    let slice = bytes.slice(r.data, r.index, end)
    r.index = end
    r.prev_rune_size = 0
    when bytes.to_string(slice) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { return "" }
    }
    return ""
}

function gostrings_reader_read_at(r: GoStringReader, offset: integer, count: integer) -> string {
    if offset < 0 or offset >= bytes.length(r.data) or count <= 0 then { return "" }
    let mutable take = count
    if offset + take > bytes.length(r.data) then { take = bytes.length(r.data) - offset }
    let mutable end = offset + take
    while end > offset and end < bytes.length(r.data) and (_runtime_bytes_get(r.data, end) & 192) == 128 {
        end -= 1
    }
    if end <= offset then { return "" }
    let slice = bytes.slice(r.data, offset, end)
    when bytes.to_string(slice) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { return "" }
    }
    return ""
}

function gostrings_reader_read_byte(mutable r: GoStringReader) -> Option<integer> {
    if r.index >= bytes.length(r.data) then { return Option.none }
    let code = _runtime_bytes_get(r.data, r.index) & 255
    r.index += 1
    r.prev_rune_size = 0
    return Option.some(value: code)
}

function gostrings_reader_read_rune(mutable r: GoStringReader) -> Option<integer> {
    let total = bytes.length(r.data)
    if r.index >= total then { return Option.none }
    let first = _runtime_bytes_get(r.data, r.index) & 255
    if first < 128 then {
        r.index += 1
        r.prev_rune_size = 1
        return Option.some(value: first)
    }
    let mutable width = 1
    if first >= 194 and first <= 223 then { width = 2 }
    else if first >= 224 and first <= 239 then { width = 3 }
    else if first >= 240 and first <= 244 then { width = 4 }
    else {
        // Continuation byte or overlong/invalid lead (0x80..0xC1, 0xF5..0xFF).
        r.index += 1
        r.prev_rune_size = 1
        return Option.some(value: 65533)
    }
    if r.index + width > total then {
        // Invalid or truncated UTF-8: consume one byte and return U+FFFD.
        r.index += 1
        r.prev_rune_size = 1
        return Option.some(value: 65533)
    }
    let mutable code = first
    if width == 2 then {
        let b1 = _runtime_bytes_get(r.data, r.index + 1) & 255
        if (b1 & 192) != 128 then {
            r.index += 1
            r.prev_rune_size = 1
            return Option.some(value: 65533)
        }
        code = ((first & 31) << 6) | (b1 & 63)
    } else if width == 3 then {
        let b1 = _runtime_bytes_get(r.data, r.index + 1) & 255
        let b2 = _runtime_bytes_get(r.data, r.index + 2) & 255
        let mutable ok = (b1 & 192) == 128 and (b2 & 192) == 128
        if first == 224 and b1 < 160 then { ok = false }
        if first == 237 and b1 > 159 then { ok = false }
        if not ok then {
            r.index += 1
            r.prev_rune_size = 1
            return Option.some(value: 65533)
        }
        code = ((first & 15) << 12) | ((b1 & 63) << 6) | (b2 & 63)
    } else if width == 4 then {
        let b1 = _runtime_bytes_get(r.data, r.index + 1) & 255
        let b2 = _runtime_bytes_get(r.data, r.index + 2) & 255
        let b3 = _runtime_bytes_get(r.data, r.index + 3) & 255
        let mutable ok = (b1 & 192) == 128 and (b2 & 192) == 128 and (b3 & 192) == 128
        if first == 240 and b1 < 144 then { ok = false }
        if first == 244 and b1 > 143 then { ok = false }
        if not ok then {
            r.index += 1
            r.prev_rune_size = 1
            return Option.some(value: 65533)
        }
        code = ((first & 7) << 18) | ((b1 & 63) << 12) | ((b2 & 63) << 6) | (b3 & 63)
    }
    r.index += width
    r.prev_rune_size = width
    return Option.some(value: code)
}

function gostrings_reader_reset(mutable r: GoStringReader, s: string) {
    r.data = bytes.from_string(s)
    r.index = 0
    r.prev_rune_size = 0
}

function gostrings_reader_seek(mutable r: GoStringReader, offset: integer, whence: integer) -> Result<integer, Error> {
    let mutable target = offset
    if whence == 1 then {
        target = r.index + offset
    } else if whence == 2 then {
        target = bytes.length(r.data) + offset
    }
    if target < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strings.Reader.Seek: negative position"))
    }
    r.index = target
    r.prev_rune_size = 0
    return Result.ok(value: target)
}

function gostrings_reader_unread_byte(mutable r: GoStringReader) -> boolean {
    if r.index <= 0 then { return false }
    if r.index > bytes.length(r.data) then {
        r.index = bytes.length(r.data)
    }
    if r.index <= 0 then { return false }
    r.index -= 1
    r.prev_rune_size = 0
    return true
}

function gostrings_reader_unread_rune(mutable r: GoStringReader) -> boolean {
    if r.prev_rune_size <= 0 or r.index < r.prev_rune_size then { return false }
    r.index -= r.prev_rune_size
    r.prev_rune_size = 0
    return true
}

function gostrings_reader_write_to(mutable r: GoStringReader) -> string {
    let rest = gostrings_reader_read(r, gostrings_reader_len(r))
    return rest
}

function gostrings_new_replacer(pairs: [string]) -> GoStringReplacer {
    return GoStringReplacer(pairs: pairs)
}

function gostrings_replacer_replace(r: GoStringReplacer, s: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < s.length() {
        let mutable matched = false
        let mutable j = 0
        while j + 1 < r.pairs.length() and not matched {
            let old = r.pairs[j]
            if old.length() > 0 and i + old.length() <= s.length() and s[from i until i + old.length()] == old then {
                out.append(r.pairs[j + 1])
                i += old.length()
                matched = true
            } else {
                j += 2
            }
        }
        if not matched then {
            out.append_char(s[i])
            i += 1
        }
    }
    return out.to_string()
}

function gostrings_replacer_write_string(r: GoStringReplacer, s: string) -> string {
    return gostrings_replacer_replace(r, s)
}

function gostrings_builder_len(sb: StringBuilder) -> integer {
    return sb.length()
}

function gostrings_builder_reset(mutable sb: StringBuilder) {
    sb.clear()
}

function gostrings_builder_string(sb: StringBuilder) -> string {
    return sb.to_string()
}

function gostrings_builder_write(mutable sb: StringBuilder, data: Bytes) -> integer {
    when bytes.to_string(data) is {
        Result.ok(value: text) => {
            sb.append(text)
            return bytes.length(data)
        }
        Result.error(problem: e) => { return 0 }
    }
    return 0
}

function gostrings_builder_write_byte(mutable sb: StringBuilder, value: integer) {
    sb.append_char(value as character)
}

function gostrings_builder_write_rune(mutable sb: StringBuilder, r: integer) {
    sb.append_char(r as character)
}

function gostrings_builder_write_string(mutable sb: StringBuilder, s: string) -> integer {
    sb.append(s)
    return s.length()
}

function gostrings_map_special(cases: [UnicodeCaseRange], s: string, which: integer) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < s.length() {
        let code = s[i] as integer
        let mutable mapped = code
        if which == 0 then {
            mapped = unicode_casetables.special_to_upper(cases, code)
        } else if which == 1 then {
            mapped = unicode_casetables.special_to_lower(cases, code)
        } else {
            mapped = unicode_casetables.special_to_title(cases, code)
        }
        out.append_char(mapped as character)
        i += 1
    }
    return out.to_string()
}

function gostrings_to_lower_special(cases: [UnicodeCaseRange], s: string) -> string {
    return gostrings_map_special(cases, s, 1)
}

function gostrings_to_upper_special(cases: [UnicodeCaseRange], s: string) -> string {
    return gostrings_map_special(cases, s, 0)
}

function gostrings_to_title_special(cases: [UnicodeCaseRange], s: string) -> string {
    return gostrings_map_special(cases, s, 2)
}

// strings.Builder.Cap: returns the underlying StringBuilder capacity.
function gostrings_builder_cap(sb: StringBuilder) -> integer {
    return _runtime_builder_capacity(sb)
}

// strings.Builder.Grow: reserves room for at least n more bytes.
function gostrings_builder_grow(mutable sb: StringBuilder, n: integer) {
    if n < 0 then {
        _runtime_fail("strings: negative Builder.Grow count")
    }
    _runtime_builder_reserve(sb, n)
}

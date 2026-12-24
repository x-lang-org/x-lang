// X standard library: byte/text extra helpers (module bstr)
//
// Rust's bstr::ByteStr / ByteString combine byte-slice operations with
// string-like helpers, and str/String expose escaping and UTF-8 boundary
// utilities.  X already implements byte and string primitives in bytes and
// strings; this module supplies the remaining helpers: ASCII/Unicode escaping,
// UTF-8 character boundaries, char-indexed slicing, reverse match helpers,
// UTF-8 chunk splitting and a few list/byte reordering utilities.

module bstr

import bytes
import errors
import format
import lists
import sort
import strings
import unicode
import utf8

record Utf8Chunk {
    valid: Bytes,
    invalid: Bytes,
}

function bstr_escape_ascii_byte(value: integer) -> string {
    if value == 9 then { return "\\t" }
    if value == 13 then { return "\\r" }
    if value == 10 then { return "\\n" }
    if value == 92 then { return "\\\\" }
    if value == 39 then { return "\\'" }
    if value == 34 then { return "\\\"" }
    if value >= 32 and value <= 126 then {
        return (value as character) as string
    }
    let hi = value / 16
    let lo = value % 16
    let alphabet = "0123456789abcdef"
    return "\\x" + (alphabet[hi] as string) + (alphabet[lo] as string)
}

function bstr_escape_ascii(data: Bytes) -> string {
    let mutable out = new_string_builder()
    let size = bytes.length(data)
    let mutable index = 0
    while index < size {
        let byte = bytes.get(data, index)
        when byte is {
            Option.some(value: value) => { out.append(bstr_escape_ascii_byte(value)) }
            Option.none => {}
        }
        index += 1
    }
    return out.to_string()
}

function bstr_escape_debug_char(ch: character) -> string {
    let code = ch as integer
    if code == 9 then { return "\\t" }
    if code == 13 then { return "\\r" }
    if code == 10 then { return "\\n" }
    if code == 92 then { return "\\\\" }
    if code == 39 then { return "\\'" }
    if code == 34 then { return "\\\"" }
    if code == 0 then { return "\\0" }
    if unicode.is_printable(ch) then {
        return ch as string
    }
    return "\\u{{" + format.integer(code, 16) + "}}"
}

function bstr_escape_default_char(ch: character) -> string {
    let code = ch as integer
    if code == 9 then { return "\\t" }
    if code == 13 then { return "\\r" }
    if code == 10 then { return "\\n" }
    if code == 92 then { return "\\\\" }
    if code == 39 then { return "\\'" }
    if code == 34 then { return "\\\"" }
    if code >= 32 and code <= 126 then {
        return ch as string
    }
    if code <= 127 then {
        let alphabet = "0123456789abcdef"
        let hi = code / 16
        let lo = code % 16
        return "\\x" + (alphabet[hi] as string) + (alphabet[lo] as string)
    }
    return "\\u{{" + format.integer(code, 16) + "}}"
}

function bstr_escape_unicode_char(ch: character) -> string {
    return "\\u{{" + format.integer(ch as integer, 16) + "}}"
}

function bstr_escape_debug(text: string) -> string {
    let mutable out = new_string_builder()
    let size = text.length()
    let mutable index = 0
    while index < size {
        out.append(bstr_escape_debug_char(text[index]))
        index += 1
    }
    return out.to_string()
}

function bstr_escape_default(text: string) -> string {
    let mutable out = new_string_builder()
    let size = text.length()
    let mutable index = 0
    while index < size {
        out.append(bstr_escape_default_char(text[index]))
        index += 1
    }
    return out.to_string()
}

function bstr_escape_unicode(text: string) -> string {
    let mutable out = new_string_builder()
    let size = text.length()
    let mutable index = 0
    while index < size {
        out.append(bstr_escape_unicode_char(text[index]))
        index += 1
    }
    return out.to_string()
}

function bstr_char_indices(text: string) -> [(integer, character)] {
    let mutable out: [(integer, character)] = []
    let mutable offset = 0
    let size = text.length()
    let mutable index = 0
    while index < size {
        let ch = text[index]
        out.push((offset, ch))
        offset += utf8.encoded_length(ch)
        index += 1
    }
    return out
}

function bstr_is_char_boundary(text: string, index: integer) -> boolean {
    if index < 0 then { return false }
    let mutable offset = 0
    let size = text.length()
    if index == 0 then { return true }
    let mutable i = 0
    while i < size {
        offset += utf8.encoded_length(text[i])
        if offset == index then { return true }
        if offset > index then { return false }
        i += 1
    }
    return offset == index
}

function bstr_floor_char_boundary(text: string, index: integer) -> integer {
    let total = utf8.byte_length(text)
    let mutable target = index
    if target < 0 then { return 0 }
    if target >= total then { return total }
    let mutable offset = 0
    let size = text.length()
    let mutable i = 0
    while i < size {
        let next = offset + utf8.encoded_length(text[i])
        if next > target then { return offset }
        offset = next
        i += 1
    }
    return offset
}

function bstr_ceil_char_boundary(text: string, index: integer) -> integer {
    let total = utf8.byte_length(text)
    if index <= 0 then { return 0 }
    if index >= total then { return total }
    let mutable offset = 0
    let size = text.length()
    let mutable i = 0
    while i < size {
        let next = offset + utf8.encoded_length(text[i])
        if next >= index then { return next }
        offset = next
        i += 1
    }
    return total
}

function bstr_slice_chars(text: string, start: integer, end: integer) -> string {
    let mutable out = new_string_builder()
    let mutable index = start
    while index < end {
        out.append_char(text[index])
        index += 1
    }
    return out.to_string()
}

function bstr_char_range_get(text: string, start: integer, end: integer) -> Option<string> {
    let size = text.length()
    if start < 0 or end < start or end > size then {
        return Option.none
    }
    return Option.some(value: bstr_slice_chars(text, start, end))
}

function bstr_get(text: string, start: integer, end: integer) -> Option<string> {
    return bstr_char_range_get(text, start, end)
}

function bstr_byte_offset_of_char(text: string, char_index: integer) -> integer {
    let mutable offset = 0
    let mutable index = 0
    while index < char_index and index < text.length() {
        offset += utf8.encoded_length(text[index])
        index += 1
    }
    return offset
}

function bstr_substr_range(haystack: string, needle: string) -> Option<(integer, integer)> {
    let found = strings.find(haystack, needle)
    when found is {
        Option.some(value: start) => {
            let left = bstr_byte_offset_of_char(haystack, start)
            let right = left + utf8.byte_length(needle)
            return Option.some(value: (left, right))
        }
        Option.none => { return Option.none }
    }
}

function bstr_rmatches(text: string, needle: string) -> [string] {
    let mutable out: [string] = []
    if needle.length() == 0 then {
        return out
    }
    let total = text.length()
    let needle_length = needle.length()
    let mutable end = total
    while end >= needle_length {
        let found = strings.last_find_before(text, needle, end)
        when found is {
            Option.some(value: start) => {
                out.push(bstr_slice_chars(text, start, start + needle_length))
                if start == 0 then { break }
                end = start
            }
            Option.none => { break }
        }
    }
    return out
}

function bstr_strip_circumfix(data: Bytes, prefix: Bytes, suffix: Bytes) -> Option<Bytes> {
    let size = bytes.length(data)
    let prefix_length = bytes.length(prefix)
    let suffix_length = bytes.length(suffix)
    if prefix_length + suffix_length > size then { return Option.none }
    let head = bytes.slice(data, 0, prefix_length)
    if not bytes.equal(head, prefix) then { return Option.none }
    let tail = bytes.slice(data, size - suffix_length, size)
    if not bytes.equal(tail, suffix) then { return Option.none }
    return Option.some(value: bytes.slice(data, prefix_length, size - suffix_length))
}

function bstr_strip_circumfix_text(text: string, prefix: string, suffix: string) -> Option<string> {
    if not strings.starts_with(text, prefix) then { return Option.none }
    if not strings.ends_with(text, suffix) then { return Option.none }
    let prefix_length = prefix.length()
    let suffix_length = suffix.length()
    let size = text.length()
    if prefix_length + suffix_length > size then { return Option.none }
    return Option.some(value: bstr_slice_chars(text, prefix_length, size - suffix_length))
}

function bstr_subslice_range_bytes(haystack: Bytes, needle: Bytes) -> Option<(integer, integer)> {
    let found = bytes.find(haystack, needle)
    when found is {
        Option.some(value: start) => {
            return Option.some(value: (start, start + bytes.length(needle)))
        }
        Option.none => { return Option.none }
    }
}

function bstr_element_offset(data: Bytes, value: integer) -> Option<integer> {
    return bytes.index_byte(data, value)
}

function bstr_as_ascii(data: Bytes) -> Option<[integer]> {
    let size = bytes.length(data)
    let mutable out: [integer] = []
    let mutable index = 0
    while index < size {
        let byte = bytes.get(data, index)
        when byte is {
            Option.some(value: value) => {
                if value > 127 then { return Option.none }
                out.push(value)
            }
            Option.none => {}
        }
        index += 1
    }
    return Option.some(value: out)
}

function bstr_chunk_by<T>(items: [T], same: function(T, T) -> boolean) -> [[T]] {
    let mutable out: [[T]] = []
    if items.length() == 0 then { return out }
    let mutable current: [T] = []
    current.push(items[0])
    let mutable index = 1
    while index < items.length() {
        if same(items[index - 1], items[index]) then {
            current.push(items[index])
        } else {
            out.push(current)
            current = []
            current.push(items[index])
        }
        index += 1
    }
    out.push(current)
    return out
}

function bstr_chunk_by_bytes(data: Bytes, same: function(integer, integer) -> boolean) -> [Bytes] {
    let size = bytes.length(data)
    let mutable out: [Bytes] = []
    if size == 0 then { return out }
    let mutable start = 0
    let mutable index = 1
    while index < size {
        let left = bytes.get(data, index - 1)
        let right = bytes.get(data, index)
        when left is {
            Option.some(value: a) => {
                when right is {
                    Option.some(value: b) => {
                        if not same(a, b) then {
                            out.push(bytes.slice(data, start, index))
                            start = index
                        }
                    }
                    Option.none => {}
                }
            }
            Option.none => {}
        }
        index += 1
    }
    out.push(bytes.slice(data, start, size))
    return out
}

function bstr_partition_dedup(items: [integer]) -> ([integer], [integer]) {
    let mutable kept: [integer] = []
    let mutable removed: [integer] = []
    let mutable index = 0
    while index < items.length() {
        if kept.length() > 0 and kept[kept.length() - 1] == items[index] then {
            removed.push(items[index])
        } else {
            kept.push(items[index])
        }
        index += 1
    }
    return (kept, removed)
}

function bstr_select_nth_unstable(items: [integer], index: integer) -> (integer, [integer], [integer]) {
    let ordered = lists.copy(items)
    sort.integers(ordered)
    let pivot = ordered[index]
    let mutable lower: [integer] = []
    let mutable higher: [integer] = []
    let mutable placed = false
    let mutable i = 0
    while i < ordered.length() {
        if ordered[i] < pivot then {
            lower.push(ordered[i])
        } else if ordered[i] > pivot then {
            higher.push(ordered[i])
        } else if not placed then {
            placed = true
        } else {
            higher.push(ordered[i])
        }
        i += 1
    }
    return (pivot, lower, higher)
}

function bstr_shift_left<T>(mutable items: [T], mid: integer) {
    let size = items.length()
    if mid < 0 or mid > size then {
        _runtime_fail("bstr.shift_left: mid out of range")
    }
    let mutable index = 0
    while index < size - mid {
        items[index] = items[index + mid]
        index += 1
    }
}

function bstr_shift_right<T>(mutable items: [T], mid: integer) {
    let size = items.length()
    if mid < 0 or mid > size then {
        _runtime_fail("bstr.shift_right: mid out of range")
    }
    let mutable index = size - 1
    while index >= mid {
        items[index] = items[index - mid]
        index -= 1
    }
}

function bstr_utf8_chunks(data: Bytes) -> [Utf8Chunk] {
    let mutable out: [Utf8Chunk] = []
    let size = bytes.length(data)
    let mutable start = 0
    while start < size {
        let remaining = bytes.slice(data, start, size)
        if utf8.is_valid(remaining) then {
            out.push(Utf8Chunk(valid: remaining, invalid: bytes.new()))
            start = size
        } else {
            let offset = utf8.validation_error_offset(remaining)
            let valid_part = bytes.slice(remaining, 0, offset)
            let mutable invalid_length = 1
            if offset + 1 < bytes.length(remaining) then {
                let b = bytes.get(remaining, offset)
                when b is {
                    Option.some(value: first) => {
                        if first >= 0 and first <= 127 then { invalid_length = 1 }
                    }
                    Option.none => {}
                }
            }
            let invalid_part = bytes.slice(remaining, offset, offset + invalid_length)
            out.push(Utf8Chunk(valid: valid_part, invalid: invalid_part))
            start += offset + invalid_length
        }
    }
    return out
}

function bstr_ascii_char_at(data: Bytes, index: integer) -> Option<integer> {
    let byte = bytes.get(data, index)
    when byte is {
        Option.some(value: value) => {
            if value <= 127 then { return Option.some(value: value) }
            return Option.none
        }
        Option.none => { return Option.none }
    }
}

function bstr_string_insert(text: string, index: integer, ch: character) -> string {
    let size = text.length()
    if index < 0 or index > size then { _runtime_fail("bstr.string_insert: index out of range") }
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < size {
        if i == index then { out.append_char(ch) }
        out.append_char(text[i])
        i += 1
    }
    if index == size then { out.append_char(ch) }
    return out.to_string()
}

function bstr_string_insert_str(text: string, index: integer, insert: string) -> string {
    let size = text.length()
    if index < 0 or index > size then { _runtime_fail("bstr.string_insert_str: index out of range") }
    let mutable out = new_string_builder()
    out.append(bstr_slice_chars(text, 0, index))
    out.append(insert)
    out.append(bstr_slice_chars(text, index, size))
    return out.to_string()
}

function bstr_string_pop(text: string) -> (string, Option<character>) {
    let size = text.length()
    if size == 0 then {
        return (text, Option.none)
    }
    return (bstr_slice_chars(text, 0, size - 1), Option.some(value: text[size - 1]))
}

function bstr_string_remove(text: string, index: integer) -> (string, character) {
    let size = text.length()
    if index < 0 or index >= size then { _runtime_fail("bstr.string_remove: index out of range") }
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < size {
        if i != index then { out.append_char(text[i]) }
        i += 1
    }
    return (out.to_string(), text[index])
}

function bstr_string_remove_matches(text: string, pattern: string) -> string {
    return strings.replace(text, pattern, "")
}

function bstr_string_replace_range(text: string, start: integer, end: integer, replacement: string) -> string {
    let size = text.length()
    if start < 0 or end < start or end > size then {
        _runtime_fail("bstr.string_replace_range: range out of bounds")
    }
    let mutable out = new_string_builder()
    out.append(bstr_slice_chars(text, 0, start))
    out.append(replacement)
    out.append(bstr_slice_chars(text, end, size))
    return out.to_string()
}

function bstr_string_retain(text: string, predicate: function(character) -> boolean) -> string {
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < text.length() {
        let ch = text[index]
        if predicate(ch) then { out.append_char(ch) }
        index += 1
    }
    return out.to_string()
}

function bstr_string_drain(text: string, start: integer, end: integer) -> (string, string) {
    let size = text.length()
    if start < 0 or end < start or end > size then {
        _runtime_fail("bstr.string_drain: range out of bounds")
    }
    return (bstr_slice_chars(text, 0, start) + bstr_slice_chars(text, end, size), bstr_slice_chars(text, start, end))
}

function bstr_string_split_off(text: string, index: integer) -> (string, string) {
    return (bstr_slice_chars(text, 0, index), bstr_slice_chars(text, index, text.length()))
}

function bstr_from_utf16_lossy(units: [integer]) -> string {
    let decoded = utf8.from_utf16(units)
    when decoded is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { return "" }
    }
}

function bstr_string_bytes(text: string) -> [integer] {
    let data = bytes.from_string(text)
    let size = bytes.length(data)
    let mutable out: [integer] = []
    let mutable index = 0
    while index < size {
        let byte = bytes.get(data, index)
        when byte is {
            Option.some(value: value) => { out.push(value) }
            Option.none => {}
        }
        index += 1
    }
    return out
}

function bstr_empty_text() -> string {
    return ""
}

function bstr_empty_list<T>() -> [T] {
    let out: [T] = []
    return out
}

function bstr_is_ascii_bytes(data: Bytes) -> boolean {
    let size = bytes.length(data)
    let mutable index = 0
    while index < size {
        let byte = bytes.get(data, index)
        when byte is {
            Option.some(value: value) => {
                if value > 127 then { return false }
            }
            Option.none => {}
        }
        index += 1
    }
    return true
}

function bstr_pop_byte(data: Bytes) -> Option<integer> {
    let size = bytes.length(data)
    if size == 0 then { return Option.none }
    let last = bytes.get(data, size - 1)
    bytes.truncate(data, size - 1)
    return last
}

function bstr_pop_byte_if(data: Bytes, predicate: function(integer) -> boolean) -> Option<integer> {
    let size = bytes.length(data)
    if size == 0 then { return Option.none }
    let last = bytes.get(data, size - 1)
    when last is {
        Option.some(value: value) => {
            if predicate(value) then {
                bytes.truncate(data, size - 1)
                return Option.some(value: value)
            }
            return Option.none
        }
        Option.none => { return Option.none }
    }
}

function bstr_insert_byte(data: Bytes, index: integer, value: integer) {
    let size = bytes.length(data)
    if index < 0 or index > size then { _runtime_fail("bstr.insert_byte: index out of range") }
    let prefix = bytes.slice(data, 0, index)
    let suffix = bytes.slice(data, index, size)
    bytes.clear(data)
    bytes.append_bytes(data, prefix)
    bytes.append(data, value)
    bytes.append_bytes(data, suffix)
}

function bstr_remove_byte(data: Bytes, index: integer) -> Option<integer> {
    let size = bytes.length(data)
    if index < 0 or index >= size then { return Option.none }
    let removed = bytes.get(data, index)
    let prefix = bytes.slice(data, 0, index)
    let suffix = bytes.slice(data, index + 1, size)
    bytes.clear(data)
    bytes.append_bytes(data, prefix)
    bytes.append_bytes(data, suffix)
    return removed
}

function bstr_resize_bytes(data: Bytes, length: integer, value: integer) {
    let size = bytes.length(data)
    if length < 0 then { _runtime_fail("bstr.resize_bytes: negative length") }
    if length < size then {
        bytes.truncate(data, length)
    } else if length > size then {
        let mutable remaining = length - size
        while remaining > 0 {
            bytes.append(data, value)
            remaining -= 1
        }
    }
}

function bstr_extend_from_within(data: Bytes, start: integer, end: integer) {
    let size = bytes.length(data)
    if start < 0 or end < start or end > size then {
        _runtime_fail("bstr.extend_from_within: range out of bounds")
    }
    bytes.append_bytes(data, bytes.slice(data, start, end))
}

function bstr_drain_bytes(data: Bytes, start: integer, end: integer) -> Bytes {
    let size = bytes.length(data)
    if start < 0 or end < start or end > size then {
        _runtime_fail("bstr.drain_bytes: range out of bounds")
    }
    let removed = bytes.slice(data, start, end)
    let prefix = bytes.slice(data, 0, start)
    let suffix = bytes.slice(data, end, size)
    bytes.clear(data)
    bytes.append_bytes(data, prefix)
    bytes.append_bytes(data, suffix)
    return removed
}

function bstr_retain_bytes(data: Bytes, predicate: function(integer) -> boolean) {
    let size = bytes.length(data)
    let mutable out = bytes.new(size)
    let mutable index = 0
    while index < size {
        let byte = bytes.get(data, index)
        when byte is {
            Option.some(value: value) => {
                if predicate(value) then { bytes.append(out, value) }
            }
            Option.none => {}
        }
        index += 1
    }
    bytes.clear(data)
    bytes.append_bytes(data, out)
}

function bstr_split_off_bytes(data: Bytes, at: integer) -> Bytes {
    let size = bytes.length(data)
    if at < 0 or at > size then { _runtime_fail("bstr.split_off_bytes: index out of range") }
    let tail = bytes.slice(data, at, size)
    bytes.truncate(data, at)
    return tail
}

function bstr_rsplit_bytes(data: Bytes, separator: Bytes) -> [Bytes] {
    let parts = bytes.split(data, separator)
    let mutable out: [Bytes] = []
    let mutable index = parts.length() - 1
    while index >= 0 {
        out.push(parts[index])
        index -= 1
    }
    return out
}

function bstr_rsplitn_bytes(data: Bytes, separator: Bytes, count: integer) -> [Bytes] {
    let parts = bytes.split_n(data, separator, count)
    let mutable out: [Bytes] = []
    let mutable index = parts.length() - 1
    while index >= 0 {
        out.push(parts[index])
        index -= 1
    }
    return out
}

function bstr_split_at_bytes(data: Bytes, at: integer) -> (Bytes, Bytes) {
    let size = bytes.length(data)
    if at < 0 or at > size then { _runtime_fail("bstr.split_at_bytes: index out of range") }
    return (bytes.slice(data, 0, at), bytes.slice(data, at, size))
}

function bstr_split_at_checked_bytes(data: Bytes, at: integer) -> Option<(Bytes, Bytes)> {
    let size = bytes.length(data)
    if at < 0 or at > size then { return Option.none }
    return Option.some(value: (bytes.slice(data, 0, at), bytes.slice(data, at, size)))
}

function bstr_rmatch_indices_text(text: string, needle: string) -> [(integer, integer)] {
    let mutable out: [(integer, integer)] = []
    if needle.length() == 0 then { return out }
    let needle_length = needle.length()
    let mutable end = text.length()
    while end >= needle_length {
        let found = strings.last_find_before(text, needle, end)
        when found is {
            Option.some(value: start) => {
                out.push((bstr_byte_offset_of_char(text, start), bstr_byte_offset_of_char(text, start) + utf8.byte_length(needle)))
                if start == 0 then { break }
                end = start
            }
            Option.none => { break }
        }
    }
    return out
}

function bstr_match_indices_text(text: string, needle: string) -> [(integer, integer)] {
    let mutable out: [(integer, integer)] = []
    if needle.length() == 0 then { return out }
    let mutable position = 0
    while position <= text.length() - needle.length() {
        let found = strings.find_from(text, needle, position)
        when found is {
            Option.some(value: start) => {
                out.push((bstr_byte_offset_of_char(text, start), bstr_byte_offset_of_char(text, start) + utf8.byte_length(needle)))
                position = start + 1
            }
            Option.none => { break }
        }
    }
    return out
}

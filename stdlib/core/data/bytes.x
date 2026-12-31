// X standard library: mutable byte sequences (module bytes)
//
// Bytes is a mutable sequence of byte values 0..255.  Lengths and indices in
// this module count bytes, not Unicode scalars.  Conversions between Bytes and
// string are explicit and validate UTF-8 in the string direction.

module bytes

import errors

function bytes_new(capacity: integer = 0) -> Bytes {
    return _runtime_bytes_new(capacity)
}

function bytes_from_string(text: string) -> Bytes {
    return _runtime_bytes_from_string(text)
}

function bytes_to_string(data: Bytes) -> Result<string, Error> {
    let converted = _runtime_bytes_to_string(data)
    if converted is string then {
        return Result.ok(value: converted)
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.invalid_data,
        message: "bytes.to_string: bytes are not valid UTF-8"))
}

function bytes_copy(data: Bytes) -> Bytes {
    return _runtime_bytes_copy(data)
}

function bytes_length(data: Bytes) -> integer {
    return _runtime_bytes_length(data)
}

// Raw byte value at data[index].  The index must already be in range
// (0 <= index < bytes_length(data)); the same "byte index is out of range"
// runtime error the C runtime's byte-index primitive raised is reported
// through errors.panic otherwise.  This is the single place in the standard
// library that reads a byte out of a Bytes value; every other module goes
// through bytes.at / bytes.get.
function bytes_at(data: Bytes, index: integer) -> integer {
    let count = bytes_length(data)
    if index < 0 or index >= count then {
        errors.panic("byte index is out of range")
    }
    return _runtime_bytes_get(data, index)
}

function bytes_is_empty(data: Bytes) -> boolean {
    return bytes_length(data) == 0
}

function bytes_get(data: Bytes, index: integer) -> Option<integer> {
    let count = bytes_length(data)
    if index < 0 or index >= count then {
        return Option.none
    }
    return Option.some(value: bytes_at(data, index))
}

function bytes_set(data: Bytes, index: integer, value: integer) {
    _runtime_bytes_set(data, index, value)
}

function bytes_append(data: Bytes, value: integer) {
    _runtime_bytes_append_byte(data, value)
}

function bytes_append_bytes(data: Bytes, other: Bytes) {
    _runtime_bytes_append_bytes(data, other)
}

function bytes_append_string(data: Bytes, text: string) {
    _runtime_bytes_append_string(data, text)
}

function bytes_slice(data: Bytes, start: integer, end: integer) -> Bytes {
    return _runtime_bytes_slice(data, start, end)
}

function bytes_clear(data: Bytes) {
    _runtime_bytes_clear(data)
}

function bytes_find(data: Bytes, needle: Bytes) -> Option<integer> {
    let data_length = bytes_length(data)
    let needle_length = bytes_length(needle)
    if needle_length == 0 then {
        return Option.some(value: 0)
    }
    if needle_length > data_length then {
        return Option.none
    }
    let limit = data_length - needle_length
    let mutable start = 0
    while start <= limit {
        let mutable matched = true
        let mutable offset = 0
        while offset < needle_length {
            if bytes_at(data, start + offset) != bytes_at(needle, offset) then {
                matched = false
                break
            }
            offset += 1
        }
        if matched then {
            return Option.some(value: start)
        }
        start += 1
    }
    return Option.none
}

function bytes_equal(a: Bytes, b: Bytes) -> boolean {
    let a_length = bytes_length(a)
    let b_length = bytes_length(b)
    if a_length != b_length then {
        return false
    }
    let mutable index = 0
    while index < a_length {
        if bytes_at(a, index) != bytes_at(b, index) then {
            return false
        }
        index += 1
    }
    return true
}

function bytes_compare(a: Bytes, b: Bytes) -> integer {
    let a_length = bytes_length(a)
    let b_length = bytes_length(b)
    let mutable common = a_length
    if b_length < common then {
        common = b_length
    }
    let mutable index = 0
    while index < common {
        let left = bytes_at(a, index)
        let right = bytes_at(b, index)
        if left < right then {
            return -1
        }
        if left > right then {
            return 1
        }
        index += 1
    }
    if a_length < b_length then {
        return -1
    }
    if a_length > b_length then {
        return 1
    }
    return 0
}

function bytes_append_ints(data: Bytes, values: [integer]) -> unit {
    let mutable index = 0
    while index < values.length() {
        bytes_append(data, values[index])
        index += 1
    }
    return
}

function bytes_append_byte_times(data: Bytes, value: integer, count: integer) -> unit {
    let mutable index = 0
    while index < count {
        bytes_append(data, value)
        index += 1
    }
    return
}

function bytes_starts_with(data: Bytes, prefix: Bytes) -> boolean {
    let n = bytes_length(prefix)
    if n > bytes_length(data) then { return false }
    let mutable i = 0
    while i < n {
        if bytes_at(data, i) != bytes_at(prefix, i) then { return false }
        i += 1
    }
    return true
}

function bytes_ends_with(data: Bytes, suffix: Bytes) -> boolean {
    let n = bytes_length(suffix)
    let l = bytes_length(data)
    if n > l then { return false }
    let mutable i = 0
    while i < n {
        if bytes_at(data, l - n + i) != bytes_at(suffix, i) then { return false }
        i += 1
    }
    return true
}

function bytes_contains(data: Bytes, needle: Bytes) -> boolean {
    let found = bytes_find(data, needle)
    when found is {
        Option.some(value: _index) => { return true }
        Option.none => { return false }
    }
}

function bytes_truncate(data: Bytes, length: integer) -> unit {
    if length < bytes_length(data) then {
        let kept = bytes_slice(data, 0, length)
        bytes_clear(data)
        bytes_append_bytes(data, kept)
    }
    return
}

function bytes_fill(data: Bytes, value: integer) -> unit {
    let n = bytes_length(data)
    let mutable i = 0
    while i < n {
        bytes_set(data, i, value)
        i += 1
    }
    return
}

// --- byte-slice search, splitting and case helpers (Go bytes-like surface) ---

function bytes_internal_find_from(data: Bytes, needle: Bytes, start: integer) -> Option<integer> {
    let data_length = bytes_length(data)
    let needle_length = bytes_length(needle)
    if needle_length == 0 then {
        if start <= data_length then {
            return Option.some(value: start)
        }
        return Option.none
    }
    if needle_length > data_length then {
        return Option.none
    }
    let mutable position = start
    if position < 0 then {
        position = 0
    }
    let limit = data_length - needle_length
    while position <= limit {
        let mutable matched = true
        let mutable offset = 0
        while offset < needle_length {
            if bytes_at(data, position + offset) != bytes_at(needle, offset) then {
                matched = false
                break
            }
            offset += 1
        }
        if matched then {
            return Option.some(value: position)
        }
        position += 1
    }
    return Option.none
}

function bytes_clone(data: Bytes) -> Bytes {
    return bytes_copy(data)
}

function bytes_index_byte(data: Bytes, value: integer) -> Option<integer> {
    if value < 0 or value > 255 then {
        return Option.none
    }
    let count = bytes_length(data)
    let mutable index = 0
    while index < count {
        if bytes_at(data, index) == value then {
            return Option.some(value: index)
        }
        index += 1
    }
    return Option.none
}

function bytes_last_index_byte(data: Bytes, value: integer) -> Option<integer> {
    if value < 0 or value > 255 then {
        return Option.none
    }
    let mutable index = bytes_length(data) - 1
    while index >= 0 {
        if bytes_at(data, index) == value then {
            return Option.some(value: index)
        }
        index -= 1
    }
    return Option.none
}

function bytes_last_index(data: Bytes, needle: Bytes) -> Option<integer> {
    let needle_length = bytes_length(needle)
    if needle_length == 0 then {
        return Option.some(value: bytes_length(data))
    }
    let needle_bytes = bytes_from_string("")
    let mutable index = bytes_length(data) - needle_length
    while index >= 0 {
        let found = bytes_internal_find_from(data, needle, index)
        when found is {
            Option.some(value: position) => {
                if position == index then {
                    return Option.some(value: index)
                }
            }
            Option.none => { }
        }
        index -= 1
    }
    return Option.none
}

function bytes_index_func(data: Bytes, predicate: function(integer) -> boolean) -> Option<integer> {
    let count = bytes_length(data)
    let mutable index = 0
    while index < count {
        if predicate(bytes_at(data, index)) then {
            return Option.some(value: index)
        }
        index += 1
    }
    return Option.none
}

function bytes_last_index_func(data: Bytes, predicate: function(integer) -> boolean) -> Option<integer> {
    let mutable index = bytes_length(data) - 1
    while index >= 0 {
        if predicate(bytes_at(data, index)) then {
            return Option.some(value: index)
        }
        index -= 1
    }
    return Option.none
}

function bytes_contains_func(data: Bytes, predicate: function(integer) -> boolean) -> boolean {
    let found = bytes_index_func(data, predicate)
    when found is {
        Option.some(value: _position) => { return true }
        Option.none => { return false }
    }
}

function bytes_index_any(data: Bytes, chars: string) -> Option<integer> {
    let set = bytes_from_string(chars)
    let set_length = bytes_length(set)
    if set_length == 0 then {
        return Option.none
    }
    let count = bytes_length(data)
    let mutable index = 0
    while index < count {
        let current = bytes_at(data, index)
        let mutable offset = 0
        while offset < set_length {
            if current == bytes_at(set, offset) then {
                return Option.some(value: index)
            }
            offset += 1
        }
        index += 1
    }
    return Option.none
}

function bytes_last_index_any(data: Bytes, chars: string) -> Option<integer> {
    let set = bytes_from_string(chars)
    let set_length = bytes_length(set)
    if set_length == 0 then {
        return Option.none
    }
    let mutable index = bytes_length(data) - 1
    while index >= 0 {
        let current = bytes_at(data, index)
        let mutable offset = 0
        while offset < set_length {
            if current == bytes_at(set, offset) then {
                return Option.some(value: index)
            }
            offset += 1
        }
        index -= 1
    }
    return Option.none
}

function bytes_contains_any(data: Bytes, chars: string) -> boolean {
    let found = bytes_index_any(data, chars)
    when found is {
        Option.some(value: _position) => { return true }
        Option.none => { return false }
    }
}

function bytes_count(data: Bytes, needle: Bytes) -> integer {
    let needle_length = bytes_length(needle)
    if needle_length == 0 then {
        return bytes_length(data) + 1
    }
    let mutable total = 0
    let mutable start = 0
    while start <= bytes_length(data) {
        let found = bytes_internal_find_from(data, needle, start)
        when found is {
            Option.some(value: position) => {
                total += 1
                start = position + needle_length
            }
            Option.none => {
                start = bytes_length(data) + 1
            }
        }
    }
    return total
}

function bytes_cut(data: Bytes, separator: Bytes) -> Option<(Bytes, Bytes)> {
    if bytes_length(separator) == 0 then {
        return Option.some(value: (bytes_new(), bytes_copy(data)))
    }
    let found = bytes_find(data, separator)
    when found is {
        Option.some(value: position) => {
            let before = bytes_slice(data, 0, position)
            let after = bytes_slice(data, position + bytes_length(separator), bytes_length(data))
            return Option.some(value: (before, after))
        }
        Option.none => { return Option.none }
    }
}

function bytes_cut_last(data: Bytes, separator: Bytes) -> Option<(Bytes, Bytes)> {
    if bytes_length(separator) == 0 then {
        return Option.some(value: (bytes_copy(data), bytes_new()))
    }
    let found = bytes_last_index(data, separator)
    when found is {
        Option.some(value: position) => {
            let before = bytes_slice(data, 0, position)
            let after = bytes_slice(data, position + bytes_length(separator), bytes_length(data))
            return Option.some(value: (before, after))
        }
        Option.none => { return Option.none }
    }
}

function bytes_cut_prefix(data: Bytes, prefix: Bytes) -> Option<Bytes> {
    if not bytes_starts_with(data, prefix) then {
        return Option.none
    }
    return Option.some(value: bytes_slice(data, bytes_length(prefix), bytes_length(data)))
}

function bytes_cut_suffix(data: Bytes, suffix: Bytes) -> Option<Bytes> {
    if not bytes_ends_with(data, suffix) then {
        return Option.none
    }
    return Option.some(value: bytes_slice(data, 0, bytes_length(data) - bytes_length(suffix)))
}

function bytes_trim_prefix(data: Bytes, prefix: Bytes) -> Bytes {
    if bytes_starts_with(data, prefix) then {
        return bytes_slice(data, bytes_length(prefix), bytes_length(data))
    }
    return bytes_copy(data)
}

function bytes_trim_suffix(data: Bytes, suffix: Bytes) -> Bytes {
    if bytes_ends_with(data, suffix) then {
        return bytes_slice(data, 0, bytes_length(data) - bytes_length(suffix))
    }
    return bytes_copy(data)
}

function bytes_internal_in_set(set: Bytes, value: integer) -> boolean {
    let count = bytes_length(set)
    let mutable index = 0
    while index < count {
        if bytes_at(set, index) == value then {
            return true
        }
        index += 1
    }
    return false
}

function bytes_trim_left_set(data: Bytes, cutset: Bytes) -> Bytes {
    let count = bytes_length(data)
    let mutable start = 0
    while start < count and bytes_internal_in_set(cutset, bytes_at(data, start)) {
        start += 1
    }
    if start == 0 then {
        return bytes_copy(data)
    }
    return bytes_slice(data, start, count)
}

function bytes_trim_right_set(data: Bytes, cutset: Bytes) -> Bytes {
    let count = bytes_length(data)
    let mutable end = count
    while end > 0 and bytes_internal_in_set(cutset, bytes_at(data, end - 1)) {
        end -= 1
    }
    if end == count then {
        return bytes_copy(data)
    }
    return bytes_slice(data, 0, end)
}

function bytes_trim_set(data: Bytes, cutset: Bytes) -> Bytes {
    return bytes_trim_right_set(bytes_trim_left_set(data, cutset), cutset)
}

function bytes_internal_space(value: integer) -> boolean {
    return value == 32 or value == 9 or value == 10 or value == 11 or value == 12 or value == 13
}

function bytes_trim_space(data: Bytes) -> Bytes {
    let count = bytes_length(data)
    let mutable start = 0
    let mutable end = count
    while start < count and bytes_internal_space(bytes_at(data, start)) {
        start += 1
    }
    while end > start and bytes_internal_space(bytes_at(data, end - 1)) {
        end -= 1
    }
    return bytes_slice(data, start, end)
}

function bytes_trim_left_func(data: Bytes, predicate: function(integer) -> boolean) -> Bytes {
    let count = bytes_length(data)
    let mutable start = 0
    while start < count and predicate(bytes_at(data, start)) {
        start += 1
    }
    return bytes_slice(data, start, count)
}

function bytes_trim_right_func(data: Bytes, predicate: function(integer) -> boolean) -> Bytes {
    let count = bytes_length(data)
    let mutable end = count
    while end > 0 and predicate(bytes_at(data, end - 1)) {
        end -= 1
    }
    return bytes_slice(data, 0, end)
}

function bytes_trim_func(data: Bytes, predicate: function(integer) -> boolean) -> Bytes {
    return bytes_trim_right_func(bytes_trim_left_func(data, predicate), predicate)
}

function bytes_repeat(data: Bytes, count: integer) -> Bytes {
    if count < 0 then {
        errors.panic("bytes.repeat: count must not be negative")
    }
    let out = bytes_new()
    let mutable repetition = 0
    while repetition < count {
        bytes_append_bytes(out, data)
        repetition += 1
    }
    return out
}

function bytes_join(items: [Bytes], separator: Bytes) -> Bytes {
    let out = bytes_new()
    let mutable index = 0
    while index < items.length() {
        if index > 0 then {
            bytes_append_bytes(out, separator)
        }
        bytes_append_bytes(out, items[index])
        index += 1
    }
    return out
}

function bytes_replace_n(data: Bytes, old: Bytes, replacement: Bytes, count: integer) -> Bytes {
    if count == 0 then {
        return bytes_copy(data)
    }
    let out = bytes_new()
    let mutable start = 0
    let mutable written = 0
    let mutable done = false
    let data_length = bytes_length(data)
    while not done {
        if count >= 0 and written >= count then {
            done = true
        } else {
            let found = bytes_internal_find_from(data, old, start)
            when found is {
                Option.some(value: position) => {
                    let end = position + bytes_length(old)
                    bytes_append_bytes(out, bytes_slice(data, start, position))
                    bytes_append_bytes(out, replacement)
                    if bytes_length(old) == 0 then {
                        if position < data_length then {
                            bytes_append(out, bytes_at(data, position))
                            start = position + 1
                        } else {
                            start = data_length
                            done = true
                        }
                    } else {
                        start = end
                    }
                    written += 1
                }
                Option.none => {
                    done = true
                }
            }
        }
    }
    if start < data_length then {
        bytes_append_bytes(out, bytes_slice(data, start, data_length))
    }
    return out
}

function bytes_replace(data: Bytes, old: Bytes, replacement: Bytes) -> Bytes {
    return bytes_replace_n(data, old, replacement, -1)
}

function bytes_split_n(data: Bytes, separator: Bytes, count: integer) -> [Bytes] {
    if count == 0 then {
        return []
    }
    if bytes_length(separator) == 0 then {
        return [bytes_copy(data)]
    }
    let data_length = bytes_length(data)
    let mutable parts: [Bytes] = []
    let mutable start = 0
    let mutable produced = 0
    let mutable done = false
    while not done {
        if count > 0 and produced >= count - 1 then {
            done = true
        } else {
            let found = bytes_internal_find_from(data, separator, start)
            when found is {
                Option.some(value: position) => {
                    parts.push(bytes_slice(data, start, position))
                    start = position + bytes_length(separator)
                    produced += 1
                }
                Option.none => {
                    done = true
                }
            }
        }
    }
    parts.push(bytes_slice(data, start, data_length))
    return parts
}

function bytes_split(data: Bytes, separator: Bytes) -> [Bytes] {
    return bytes_split_n(data, separator, -1)
}

function bytes_split_after_n(data: Bytes, separator: Bytes, count: integer) -> [Bytes] {
    if count == 0 then {
        return []
    }
    if bytes_length(separator) == 0 then {
        return [bytes_copy(data)]
    }
    let data_length = bytes_length(data)
    let mutable parts: [Bytes] = []
    let mutable start = 0
    let mutable produced = 0
    let mutable done = false
    while not done {
        if count > 0 and produced >= count - 1 then {
            done = true
        } else {
            let found = bytes_internal_find_from(data, separator, start)
            when found is {
                Option.some(value: position) => {
                    let end = position + bytes_length(separator)
                    parts.push(bytes_slice(data, start, end))
                    start = end
                    produced += 1
                }
                Option.none => {
                    done = true
                }
            }
        }
    }
    parts.push(bytes_slice(data, start, data_length))
    return parts
}

function bytes_split_after(data: Bytes, separator: Bytes) -> [Bytes] {
    return bytes_split_after_n(data, separator, -1)
}

function bytes_fields(data: Bytes) -> [Bytes] {
    return bytes_fields_func(data, bytes_internal_space)
}

function bytes_fields_func(data: Bytes, is_separator: function(integer) -> boolean) -> [Bytes] {
    let count = bytes_length(data)
    let mutable fields: [Bytes] = []
    let mutable index = 0
    while index < count {
        while index < count and is_separator(bytes_at(data, index)) {
            index += 1
        }
        if index < count then {
            let start = index
            while index < count and not is_separator(bytes_at(data, index)) {
                index += 1
            }
            fields.push(bytes_slice(data, start, index))
        }
    }
    return fields
}

function bytes_lines(data: Bytes) -> [Bytes] {
    let count = bytes_length(data)
    let mutable lines: [Bytes] = []
    let mutable start = 0
    let mutable index = 0
    while index < count {
        if bytes_at(data, index) == 10 then {
            let mutable end = index
            if end > start and bytes_at(data, end - 1) == 13 then {
                end -= 1
            }
            lines.push(bytes_slice(data, start, end))
            start = index + 1
        }
        index += 1
    }
    if start < count then {
        let mutable end = count
        if end > start and bytes_at(data, end - 1) == 13 then {
            end -= 1
        }
        lines.push(bytes_slice(data, start, end))
    }
    return lines
}

function bytes_equal_fold(a: Bytes, b: Bytes) -> boolean {
    if bytes_length(a) != bytes_length(b) then {
        return false
    }
    let count = bytes_length(a)
    let mutable index = 0
    while index < count {
        let mutable left = bytes_at(a, index)
        let mutable right = bytes_at(b, index)
        if left >= 65 and left <= 90 then { left += 32 }
        if right >= 65 and right <= 90 then { right += 32 }
        if left != right then {
            return false
        }
        index += 1
    }
    return true
}

function bytes_to_lower(data: Bytes) -> Bytes {
    let out = bytes_copy(data)
    let mutable index = 0
    while index < bytes_length(out) {
        let value = bytes_at(out, index)
        if value >= 65 and value <= 90 then {
            bytes_set(out, index, value + 32)
        }
        index += 1
    }
    return out
}

function bytes_to_upper(data: Bytes) -> Bytes {
    let out = bytes_copy(data)
    let mutable index = 0
    while index < bytes_length(out) {
        let value = bytes_at(out, index)
        if value >= 97 and value <= 122 then {
            bytes_set(out, index, value - 32)
        }
        index += 1
    }
    return out
}

function bytes_to_title(data: Bytes) -> Bytes {
    let out = bytes_copy(data)
    let mutable index = 0
    let mutable start_of_word = true
    while index < bytes_length(out) {
        let value = bytes_at(out, index)
        if value >= 97 and value <= 122 and start_of_word then {
            bytes_set(out, index, value - 32)
        }
        if (value >= 65 and value <= 90) or (value >= 97 and value <= 122) or (value >= 48 and value <= 57) then {
            start_of_word = false
        } else {
            start_of_word = true
        }
        index += 1
    }
    return out
}

// Appends one Unicode scalar as its UTF-8 byte sequence.
function bytes_append_char(mutable data: Bytes, ch: character) {
    let code = ch as integer
    if code <= 0x7F then {
        bytes_append(data, code)
    } else if code <= 0x7FF then {
        bytes_append(data, 0xC0 | (code >> 6))
        bytes_append(data, 0x80 | (code & 0x3F))
    } else if code <= 0xFFFF then {
        bytes_append(data, 0xE0 | (code >> 12))
        bytes_append(data, 0x80 | ((code >> 6) & 0x3F))
        bytes_append(data, 0x80 | (code & 0x3F))
    } else {
        bytes_append(data, 0xF0 | (code >> 18))
        bytes_append(data, 0x80 | ((code >> 12) & 0x3F))
        bytes_append(data, 0x80 | ((code >> 6) & 0x3F))
        bytes_append(data, 0x80 | (code & 0x3F))
    }
}

// Finds the byte offset of the UTF-8 encoding of ch.
function bytes_index_rune(data: Bytes, ch: character) -> Option<integer> {
    let needle = bytes_new(0)
    bytes_append_char(needle, ch)
    return bytes_find(data, needle)
}

function bytes_contains_rune(data: Bytes, ch: character) -> boolean {
    let index = bytes_index_rune(data, ch)
    when index is {
        Option.some(value: found) => { return true }
        Option.none => { return false }
    }
    return false
}

// Applies transform to every byte, returning a new Bytes value.
function bytes_map(data: Bytes, transform: function(integer) -> integer) -> Bytes {
    let out = bytes_copy(data)
    let mutable index = 0
    while index < bytes_length(out) {
        bytes_set(out, index, transform(bytes_at(out, index)))
        index += 1
    }
    return out
}

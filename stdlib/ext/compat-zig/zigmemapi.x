// X standard library compatibility layer: Zig memory/list helpers (module zigmemapi)
//
// Generic growable-list operations over X lists, byte-buffer allocation and
// resizing over X Bytes, packed integer reads/writes and text utilities that
// back the std.mem and std.array_list declaration surfaces.

module zigmemapi

import bytes
import strings
import lists
import binary

// ---------------------------------------------------------------------------
// Generic list helpers (serve std.array_list method surface)
// ---------------------------------------------------------------------------

function zigmemapi_list_append<T>(mutable items: [T], value: T) {
    items.push(value)
}

function zigmemapi_list_append_slice<T>(mutable items: [T], other: [T]) {
    let mutable i = 0
    while i < other.length() {
        items.push(other[i])
        i = i + 1
    }
}

function zigmemapi_list_append_n_times<T>(mutable items: [T], value: T, count: integer) {
    let mutable i = 0
    while i < count {
        items.push(value)
        i = i + 1
    }
}

function zigmemapi_list_insert<T>(mutable items: [T], index: integer, value: T) {
    lists.insert(items, index, value)
}

function zigmemapi_list_insert_slice<T>(mutable items: [T], index: integer, other: [T]) {
    let mutable at = index
    let mutable i = 0
    while i < other.length() {
        lists.insert(items, at, other[i])
        at = at + 1
        i = i + 1
    }
}

function zigmemapi_list_pop<T>(mutable items: [T]) -> Option<T> {
    return lists.pop(items)
}

function zigmemapi_list_ordered_remove<T>(mutable items: [T], index: integer) -> Option<T> {
    return lists.remove(items, index)
}

function zigmemapi_list_swap_remove<T>(mutable items: [T], index: integer) -> Option<T> {
    return lists.swap_remove(items, index)
}

function zigmemapi_list_clear<T>(mutable items: [T]) {
    items.clear()
}

function zigmemapi_list_resize<T>(mutable items: [T], new_len: integer, value: T) {
    lists.resize(items, new_len, value)
}

function zigmemapi_list_shrink<T>(mutable items: [T], new_len: integer) {
    lists.truncate(items, new_len)
}

function zigmemapi_list_clone<T>(items: [T]) -> [T] {
    return lists.copy(items)
}

function zigmemapi_list_replace_range<T>(mutable items: [T], start: integer, end: integer, replacement: [T]) {
    lists.delete_range(items, start, end)
    let mutable at = start
    let mutable i = 0
    while i < replacement.length() {
        lists.insert(items, at, replacement[i])
        at = at + 1
        i = i + 1
    }
}

function zigmemapi_list_remove_range<T>(mutable items: [T], start: integer, count: integer) {
    lists.delete_range(items, start, start + count)
}

function zigmemapi_list_remove_many_ordered<T>(mutable items: [T], indexes: [integer]) {
    let sorted = lists.copy(indexes)
    sort_integers_desc(sorted)
    let mutable i = 0
    while i < sorted.length() {
        let _ = lists.remove(items, sorted[i])
        i = i + 1
    }
}

function sort_integers_desc(mutable items: [integer]) {
    let mutable i = 1
    while i < items.length() {
        let key = items[i]
        let mutable j = i - 1
        while j >= 0 and items[j] < key {
            items[j + 1] = items[j]
            j = j - 1
        }
        items[j + 1] = key
        i = i + 1
    }
}

// ---------------------------------------------------------------------------
// UTF-8/byte-buffer allocation helpers (serve std.mem.Allocator surface)
// ---------------------------------------------------------------------------

function zigmemapi_alloc_zeroed(count: integer) -> Bytes {
    let mutable size = 0
    if count > 0 then { size = count }
    let out = bytes.new(size)
    if count > 0 then { bytes.append_byte_times(out, 0, count) }
    return out
}

function zigmemapi_alloc_clone(data: Bytes) -> Bytes {
    return bytes.copy(data)
}

function zigmemapi_alloc_resize(data: Bytes, new_len: integer) -> Bytes {
    let current = bytes.length(data)
    if new_len < current then {
        bytes.truncate(data, new_len)
        return data
    }
    if new_len > current then {
        bytes.append_byte_times(data, 0, new_len - current)
    }
    return data
}

function zigmemapi_release_bytes(data: Bytes) {
    bytes.clear(data)
}

// ---------------------------------------------------------------------------
// Alignment and byte-order helpers
// ---------------------------------------------------------------------------

function zigmemapi_align_in_bytes(addr: integer, alignment: integer) -> integer {
    if alignment <= 1 then { return addr }
    let rem = addr % alignment
    if rem == 0 then { return addr }
    return addr + (alignment - rem)
}

function zigmemapi_align_pointer_offset(ptr: integer, alignment: integer) -> integer {
    if alignment <= 1 then { return 0 }
    let rem = ptr % alignment
    if rem == 0 then { return 0 }
    return alignment - rem
}

function zigmemapi_is_aligned(addr: integer, alignment: integer) -> boolean {
    if alignment <= 1 then { return true }
    return (addr % alignment) == 0
}

function zigmemapi_bswap16(value: integer) -> integer {
    return ((value & 255) << 8) | ((value >> 8) & 255)
}

function zigmemapi_bswap32(value: integer) -> integer {
    return ((value & 255) << 24) | ((value & 65280) << 8) | ((value >> 8) & 65280) | ((value >> 24) & 255)
}

function zigmemapi_bswap64(value: integer) -> integer {
    let a = zigmemapi_bswap32(value & 4294967295)
    let b = zigmemapi_bswap32((value >> 32) & 4294967295)
    return (a << 32) | b
}

// ---------------------------------------------------------------------------
// Text/search helpers for std.mem
// ---------------------------------------------------------------------------

function zigmemapi_all_equal<T>(items: [T], value: T) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] != value then { return false }
        i = i + 1
    }
    return true
}

function zigmemapi_concat<T>(a: [T], b: [T]) -> [T] {
    return lists.concat(a, b)
}

function zigmemapi_collapse_repeats_len(text: string) -> integer {
    if text.length() == 0 then { return 0 }
    let mutable count = 1
    let mutable i = 1
    while i < text.length() {
        if text[i] != text[i - 1] then { count = count + 1 }
        i = i + 1
    }
    return count
}

function zigmemapi_tokens(text: string, separator: string) -> [string] {
    let parts = strings.split(text, separator)
    let mutable out: [string] = []
    let mutable i = 0
    while i < parts.length() {
        if parts[i].length() > 0 then { out.push(parts[i]) }
        i = i + 1
    }
    return out
}

function zigmemapi_contains_at_least_scalar(text: string, needle: string, minimum: integer) -> boolean {
    return strings.count(text, needle) >= minimum
}

function zigmemapi_rotate_left<T>(mutable items: [T], amount: integer) {
    lists.rotate_left(items, amount)
}

function zigmemapi_rotate_right<T>(mutable items: [T], amount: integer) {
    lists.rotate_right(items, amount)
}

function zigmemapi_reverse<T>(mutable items: [T]) {
    lists.reverse_in_place(items)
}

// ---------------------------------------------------------------------------
// Packed / variable length integer I/O
// ---------------------------------------------------------------------------

function zigmemapi_read_int(data: Bytes, offset: integer, width: integer, little: boolean) -> integer {
    return binary.read_unsigned(data, offset, width, not little)
}

function zigmemapi_write_int(data: Bytes, offset: integer, value: integer, width: integer, little: boolean) {
    if offset < 0 or offset + width > bytes.length(data) then { return }
    let mutable i = 0
    while i < width {
        let mutable shift = (width - 1 - i) * 8
        if little then { shift = i * 8 }
        bytes.set(data, offset + i, (value >> shift) & 255)
        i = i + 1
    }
}

function zigmemapi_read_var_int(data: Bytes, offset: integer) -> Result<VarintResult, Error> {
    return binary.decode_varint(data, offset)
}

function zigmemapi_write_var_int(value: integer) -> Bytes {
    return binary.encode_varint(value)
}

function zigmemapi_text_equal(a: string, b: string) -> boolean {
    return a == b
}

function zigmemapi_text_not_equal(a: string, b: string) -> boolean {
    return a != b
}

function zigmemapi_byte_swap(value: integer, width: integer) -> integer {
    if width == 2 then { return zigmemapi_bswap16(value) }
    if width == 4 then { return zigmemapi_bswap32(value) }
    if width == 8 then { return zigmemapi_bswap64(value) }
    return value
}

function zigmemapi_trim_start_set(text: string, cutset: string) -> string {
    return strings_trim_start_set(text, cutset)
}

function zigmemapi_trim_end_set(text: string, cutset: string) -> string {
    return strings_trim_end_set(text, cutset)
}

function zigmemapi_trim_set(text: string, cutset: string) -> string {
    return strings_trim_set(text, cutset)
}

function zigmemapi_window<T>(items: [T], size: integer) -> [[T]] {
    return lists.windows(items, size)
}

function zigmemapi_find_max(items: [integer]) -> integer {
    if items.length() == 0 then { return -1 }
    let mutable best = items[0]
    let mutable index = 0
    let mutable i = 1
    while i < items.length() {
        if items[i] > best then {
            best = items[i]
            index = i
        }
        i = i + 1
    }
    return index
}

function zigmemapi_find_min(items: [integer]) -> integer {
    if items.length() == 0 then { return -1 }
    let mutable best = items[0]
    let mutable index = 0
    let mutable i = 1
    while i < items.length() {
        if items[i] < best then {
            best = items[i]
            index = i
        }
        i = i + 1
    }
    return index
}

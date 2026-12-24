// X standard library: dynamic list helpers (module lists).
// Unless a function name contains in_place or its parameter is mutable,
// operations return new lists and never modify their input.

module lists

import errors
import strings

function lists_is_empty<T>(items: [T]) -> boolean {
    return items.length() == 0
}

function lists_contains<T>(items: [T], value: T) -> boolean {
    let count = items.length()
    let mutable i = 0
    while i < count {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function lists_index_of<T>(items: [T], value: T) -> Option<integer> {
    let count = items.length()
    let mutable i = 0
    while i < count {
        if items[i] == value then {
            return Option.some(value: i)
        }
        i += 1
    }
    return Option.none
}

function lists_last_index_of<T>(items: [T], value: T) -> Option<integer> {
    let mutable i = items.length() - 1
    while i >= 0 {
        if items[i] == value then {
            return Option.some(value: i)
        }
        i -= 1
    }
    return Option.none
}

function lists_copy<T>(items: [T]) -> [T] {
    let mutable out: [T] = []
    let count = items.length()
    let mutable i = 0
    while i < count {
        out.push(items[i])
        i += 1
    }
    return out
}

function lists_reversed<T>(items: [T]) -> [T] {
    let mutable out: [T] = []
    let mutable i = items.length() - 1
    while i >= 0 {
        out.push(items[i])
        i -= 1
    }
    return out
}

function lists_reverse_in_place<T>(mutable items: [T]) {
    let mutable left = 0
    let mutable right = items.length() - 1
    while left < right {
        let saved = items[left]
        items[left] = items[right]
        items[right] = saved
        left += 1
        right -= 1
    }
}

function lists_concat<T>(a: [T], b: [T]) -> [T] {
    let mutable out: [T] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i])
        i += 1
    }
    i = 0
    while i < b.length() {
        out.push(b[i])
        i += 1
    }
    return out
}

function lists_repeat<T>(value: T, count: integer) -> [T] {
    if count < 0 then {
        _runtime_fail("lists.repeat: count must not be negative")
    }
    let mutable out: [T] = []
    let mutable i = 0
    while i < count {
        out.push(value)
        i += 1
    }
    return out
}

function lists_zip<A, B>(a: [A], b: [B]) -> [(A, B)] {
    let count = lists_min_integer(a.length(), b.length())
    let mutable out: [(A, B)] = []
    let mutable i = 0
    while i < count {
        out.push((a[i], b[i]))
        i += 1
    }
    return out
}

function lists_min_integer(a: integer, b: integer) -> integer {
    if a < b then {
        return a
    }
    return b
}

function lists_flatten<T>(matrix: [[T]]) -> [T] {
    let mutable out: [T] = []
    let mutable i = 0
    while i < matrix.length() {
        let row = matrix[i]
        let mutable j = 0
        while j < row.length() {
            out.push(row[j])
            j += 1
        }
        i += 1
    }
    return out
}

function lists_unique<T>(items: [T]) -> [T] {
    let mutable out: [T] = []
    let mutable i = 0
    while i < items.length() {
        if not lists_contains(out, items[i]) then {
            out.push(items[i])
        }
        i += 1
    }
    return out
}

function lists_fill<T>(mutable items: [T], value: T) {
    let count = items.length()
    let mutable i = 0
    while i < count {
        items[i] = value
        i += 1
    }
}

function lists_swap<T>(mutable items: [T], i: integer, j: integer) {
    let saved = items[i]
    items[i] = items[j]
    items[j] = saved
}

function lists_first<T>(items: [T]) -> Option<T> {
    if items.length() == 0 then {
        return Option.none
    }
    return Option.some(value: items[0])
}

function lists_last<T>(items: [T]) -> Option<T> {
    let count = items.length()
    if count == 0 then {
        return Option.none
    }
    return Option.some(value: items[count - 1])
}

function lists_get<T>(items: [T], index: integer) -> Option<T> {
    if index < 0 or index >= items.length() then {
        return Option.none
    }
    return Option.some(value: items[index])
}

function lists_get_or<T>(items: [T], index: integer, fallback: T) -> T {
    if index < 0 or index >= items.length() then {
        return fallback
    }
    return items[index]
}

function lists_push<T>(mutable items: [T], value: T) {
    items.push(value)
}

function lists_pop<T>(mutable items: [T]) -> Option<T> {
    let count = items.length()
    if count == 0 then {
        return Option.none
    }
    let value = items[count - 1]
    items.pop()
    return Option.some(value: value)
}

function lists_insert<T>(mutable items: [T], index: integer, value: T) {
    let count = items.length()
    if index < 0 or index > count then {
        _runtime_fail("lists.insert: index out of range")
    }
    items.push(value)
    let mutable i = count
    while i > index {
        items[i] = items[i - 1]
        i -= 1
    }
    items[index] = value
}

function lists_remove<T>(mutable items: [T], index: integer) -> Option<T> {
    let count = items.length()
    if index < 0 or index >= count then {
        return Option.none
    }
    let removed = items[index]
    let mutable i = index
    while i < count - 1 {
        items[i] = items[i + 1]
        i += 1
    }
    items.pop()
    return Option.some(value: removed)
}

function lists_delete_range<T>(mutable items: [T], start: integer, end: integer) {
    let count = items.length()
    let mutable range_start = start
    let mutable range_end = end
    if range_start < 0 then { range_start = 0 }
    if range_end > count then { range_end = count }
    if range_start >= range_end then { return }
    let mutable read = range_end
    let mutable write = range_start
    while read < count {
        items[write] = items[read]
        write += 1
        read += 1
    }
    let target_length = count - (range_end - range_start)
    while items.length() > target_length {
        items.pop()
    }
}

function lists_clear<T>(mutable items: [T]) {
    items.clear()
}

function lists_extend<T>(mutable items: [T], other: [T]) {
    let mutable i = 0
    while i < other.length() {
        items.push(other[i])
        i += 1
    }
}

function lists_truncate<T>(mutable items: [T], length: integer) {
    if length < 0 then {
        _runtime_fail("lists.truncate: length must not be negative")
    }
    while items.length() > length {
        items.pop()
    }
}

function lists_resize<T>(mutable items: [T], length: integer, value: T) {
    if length < 0 then {
        _runtime_fail("lists.resize: length must not be negative")
    }
    while items.length() > length {
        items.pop()
    }
    while items.length() < length {
        items.push(value)
    }
}

function lists_swap_remove<T>(mutable items: [T], index: integer) -> Option<T> {
    let count = items.length()
    if index < 0 or index >= count then {
        return Option.none
    }
    let removed = items[index]
    let last_index = count - 1
    if index != last_index then {
        items[index] = items[last_index]
    }
    items.pop()
    return Option.some(value: removed)
}

function lists_retain<T>(mutable items: [T], predicate: function(T) -> boolean) {
    let count = items.length()
    let mutable write = 0
    let mutable read = 0
    while read < count {
        let value = items[read]
        if predicate(value) then {
            items[write] = value
            write += 1
        }
        read += 1
    }
    while items.length() > write {
        items.pop()
    }
}

function lists_dedup<T>(mutable items: [T]) {
    let count = items.length()
    if count == 0 then { return }
    let mutable write = 1
    let mutable read = 1
    while read < count {
        if items[read] != items[write - 1] then {
            items[write] = items[read]
            write += 1
        }
        read += 1
    }
    while items.length() > write {
        items.pop()
    }
}

function lists_drain<T>(mutable items: [T], start: integer, end: integer) -> [T] {
    let count = items.length()
    let mutable range_start = start
    let mutable range_end = end
    if range_start < 0 then { range_start = 0 }
    if range_end > count then { range_end = count }
    let mutable removed: [T] = []
    let mutable i = range_start
    while i < range_end {
        removed.push(items[i])
        i += 1
    }
    lists_delete_range(items, range_start, range_end)
    return removed
}

function lists_split_off<T>(mutable items: [T], index: integer) -> [T] {
    let count = items.length()
    if index < 0 or index > count then {
        _runtime_fail("lists.split_off: index out of range")
    }
    let mutable tail: [T] = []
    let mutable i = index
    while i < count {
        tail.push(items[i])
        i += 1
    }
    lists_truncate(items, index)
    return tail
}

function lists_rotate_left<T>(mutable items: [T], count: integer) {
    let n = items.length()
    if n == 0 then { return }
    let mutable shift = count % n
    if shift < 0 then { shift += n }
    if shift == 0 then { return }
    let mutable temp: [T] = []
    let mutable i = 0
    while i < shift {
        temp.push(items[i])
        i += 1
    }
    while i < n {
        items[i - shift] = items[i]
        i += 1
    }
    i = 0
    while i < shift {
        items[n - shift + i] = temp[i]
        i += 1
    }
}

function lists_rotate_right<T>(mutable items: [T], count: integer) {
    let n = items.length()
    if n == 0 then { return }
    let mutable shift = count % n
    if shift < 0 then { shift += n }
    if shift == 0 then { return }
    lists_rotate_left(items, n - shift)
}

function lists_equal<T>(a: [T], b: [T]) -> boolean {
    if a.length() != b.length() then {
        return false
    }
    let mutable i = 0
    while i < a.length() {
        if a[i] != b[i] then {
            return false
        }
        i += 1
    }
    return true
}

function lists_starts_with<T>(items: [T], prefix: [T]) -> boolean {
    if prefix.length() > items.length() then {
        return false
    }
    let mutable i = 0
    while i < prefix.length() {
        if items[i] != prefix[i] then {
            return false
        }
        i += 1
    }
    return true
}

function lists_ends_with<T>(items: [T], suffix: [T]) -> boolean {
    if suffix.length() > items.length() then {
        return false
    }
    let offset = items.length() - suffix.length()
    let mutable i = 0
    while i < suffix.length() {
        if items[offset + i] != suffix[i] then {
            return false
        }
        i += 1
    }
    return true
}

function lists_compact<T>(items: [T]) -> [T] {
    let mutable out: [T] = []
    let mutable i = 0
    while i < items.length() {
        if out.length() == 0 or items[i] != out[out.length() - 1] then {
            out.push(items[i])
        }
        i += 1
    }
    return out
}

function lists_chunk<T>(items: [T], size: integer) -> [[T]] {
    if size <= 0 then {
        _runtime_fail("lists.chunk: size must be positive")
    }
    let mutable out: [[T]] = []
    let mutable start = 0
    let count = items.length()
    while start < count {
        let mutable end = start + size
        if end > count then { end = count }
        let mutable piece: [T] = []
        let mutable i = start
        while i < end {
            piece.push(items[i])
            i += 1
        }
        out.push(piece)
        start = end
    }
    return out
}

function lists_windows<T>(items: [T], size: integer) -> [[T]] {
    if size <= 0 then {
        _runtime_fail("lists.windows: size must be positive")
    }
    let mutable out: [[T]] = []
    let count = items.length()
    if size > count then {
        return out
    }
    let mutable start = 0
    while start + size <= count {
        let mutable piece: [T] = []
        let mutable i = start
        while i < start + size {
            piece.push(items[i])
            i += 1
        }
        out.push(piece)
        start += 1
    }
    return out
}

function lists_repeat_items<T>(items: [T], count: integer) -> [T] {
    if count < 0 then {
        _runtime_fail("lists.repeat_items: count must not be negative")
    }
    let mutable out: [T] = []
    let mutable c = 0
    while c < count {
        let mutable i = 0
        while i < items.length() {
            out.push(items[i])
            i += 1
        }
        c += 1
    }
    return out
}

function lists_sum_integers(items: [integer]) -> integer {
    let mutable total = 0
    let mutable i = 0
    while i < items.length() {
        total += items[i]
        i += 1
    }
    return total
}

function lists_sum_floats(items: [float]) -> float {
    let mutable total = 0.0
    let mutable i = 0
    while i < items.length() {
        total += items[i]
        i += 1
    }
    return total
}

function lists_min_integers(items: [integer]) -> Option<integer> {
    if items.length() == 0 then { return Option.none }
    let mutable best = items[0]
    let mutable i = 1
    while i < items.length() {
        if items[i] < best then { best = items[i] }
        i += 1
    }
    return Option.some(value: best)
}

function lists_max_integers(items: [integer]) -> Option<integer> {
    if items.length() == 0 then { return Option.none }
    let mutable best = items[0]
    let mutable i = 1
    while i < items.length() {
        if items[i] > best then { best = items[i] }
        i += 1
    }
    return Option.some(value: best)
}

function lists_min_strings(items: [string]) -> Option<string> {
    if items.length() == 0 then { return Option.none }
    let mutable best = items[0]
    let mutable i = 1
    while i < items.length() {
        if items[i] < best then { best = items[i] }
        i += 1
    }
    return Option.some(value: best)
}

function lists_max_strings(items: [string]) -> Option<string> {
    if items.length() == 0 then { return Option.none }
    let mutable best = items[0]
    let mutable i = 1
    while i < items.length() {
        if items[i] > best then { best = items[i] }
        i += 1
    }
    return Option.some(value: best)
}

function lists_min_floats(items: [float]) -> Option<float> {
    if items.length() == 0 then { return Option.none }
    let mutable best = items[0]
    let mutable i = 1
    while i < items.length() {
        let v = items[i]
        if v == v and (best != best or v < best) then { best = v }
        i += 1
    }
    return Option.some(value: best)
}

function lists_max_floats(items: [float]) -> Option<float> {
    if items.length() == 0 then { return Option.none }
    let mutable best = items[0]
    let mutable i = 1
    while i < items.length() {
        let v = items[i]
        if v == v and (best != best or v > best) then { best = v }
        i += 1
    }
    return Option.some(value: best)
}

// Splits a list at index into copied left and right lists.  Fails at runtime
// when index is outside 0..length.
function lists_split_at<T>(items: [T], index: integer) -> ([T], [T]) {
    let count = items.length()
    if index < 0 or index > count then {
        _runtime_fail("lists.split_at: index out of range")
    }
    let mutable left: [T] = []
    let mutable compress = 0
    while compress < index {
        left.push(items[compress])
        compress += 1
    }
    let mutable right: [T] = []
    let mutable i = index
    while i < count {
        right.push(items[i])
        i += 1
    }
    return (left, right)
}

// Returns the first element and the remaining copied tail, or none when empty.
function lists_split_first<T>(items: [T]) -> Option<(T, [T])> {
    let count = items.length()
    if count == 0 then {
        return Option.none
    }
    let first = items[0]
    let mutable tail: [T] = []
    let mutable i = 1
    while i < count {
        tail.push(items[i])
        i += 1
    }
    return Option.some(value: (first, tail))
}

// Returns the last element and the copied preceding prefix, or none when empty.
function lists_split_last<T>(items: [T]) -> Option<(T, [T])> {
    let count = items.length()
    if count == 0 then {
        return Option.none
    }
    let last = items[count - 1]
    let mutable prefix: [T] = []
    let mutable i = 0
    while i < count - 1 {
        prefix.push(items[i])
        i += 1
    }
    return Option.some(value: (last, prefix))
}

// Splits items into non-overlapping chunks of exactly size elements; any
// trailing partial chunk is discarded.
function lists_chunks_exact<T>(items: [T], size: integer) -> [[T]] {
    if size <= 0 then {
        _runtime_fail("lists.chunks_exact: size must be positive")
    }
    let count = items.length()
    let mutable out: [[T]] = []
    let mutable start = 0
    while start + size <= count {
        let mutable part: [T] = []
        let mutable i = start
        while i < start + size {
            part.push(items[i])
            i += 1
        }
        out.push(part)
        start += size
    }
    return out
}

// Predicate and comparator helpers (Go slices/ Rust slice style).

function lists_contains_func<T>(items: [T], predicate: function(T) -> boolean) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if predicate(items[i]) then {
            return true
        }
        i += 1
    }
    return false
}

function lists_index_func<T>(items: [T], predicate: function(T) -> boolean) -> Option<integer> {
    let mutable i = 0
    while i < items.length() {
        if predicate(items[i]) then {
            return Option.some(value: i)
        }
        i += 1
    }
    return Option.none
}

function lists_equal_func<T>(a: [T], b: [T], equal: function(T, T) -> boolean) -> boolean {
    if a.length() != b.length() then {
        return false
    }
    let mutable i = 0
    while i < a.length() {
        if not equal(a[i], b[i]) then {
            return false
        }
        i += 1
    }
    return true
}

// Removes adjacent elements considered equal by the supplied predicate,
// keeping the first element of each run (Go slices.CompactFunc).
function lists_compact_func<T>(items: [T], equal: function(T, T) -> boolean) -> [T] {
    let count = items.length()
    let mutable out: [T] = []
    if count == 0 then {
        return out
    }
    out.push(items[0])
    let mutable i = 1
    while i < count {
        if not equal(out[out.length() - 1], items[i]) then {
            out.push(items[i])
        }
        i += 1
    }
    return out
}

// Deletes every element matching predicate in place, preserving order.
function lists_delete_func<T>(mutable items: [T], predicate: function(T) -> boolean) {
    let count = items.length()
    let mutable write = 0
    let mutable read = 0
    while read < count {
        if not predicate(items[read]) then {
            items[write] = items[read]
            write += 1
        }
        read += 1
    }
    lists_truncate(items, write)
}

// Returns the maximum element using compare(a, b) < 0 / == 0 / > 0.
function lists_max_with<T>(items: [T], compare: function(T, T) -> integer) -> Option<T> {
    let count = items.length()
    if count == 0 then {
        return Option.none
    }
    let mutable best = items[0]
    let mutable i = 1
    while i < count {
        if compare(items[i], best) > 0 then {
            best = items[i]
        }
        i += 1
    }
    return Option.some(value: best)
}

function lists_min_with<T>(items: [T], compare: function(T, T) -> integer) -> Option<T> {
    let count = items.length()
    if count == 0 then {
        return Option.none
    }
    let mutable best = items[0]
    let mutable i = 1
    while i < count {
        if compare(items[i], best) < 0 then {
            best = items[i]
        }
        i += 1
    }
    return Option.some(value: best)
}

function lists_compare_integers(a: [integer], b: [integer]) -> integer {
    let shared = lists_min_integer(a.length(), b.length())
    let mutable i = 0
    while i < shared {
        if a[i] < b[i] then {
            return -1
        }
        if a[i] > b[i] then {
            return 1
        }
        i += 1
    }
    if a.length() < b.length() then {
        return -1
    }
    if a.length() > b.length() then {
        return 1
    }
    return 0
}

function lists_compare_strings(a: [string], b: [string]) -> integer {
    let shared = lists_min_integer(a.length(), b.length())
    let mutable i = 0
    while i < shared {
        let order = strings.compare(a[i], b[i])
        if order < 0 then {
            return -1
        }
        if order > 0 then {
            return 1
        }
        i += 1
    }
    if a.length() < b.length() then {
        return -1
    }
    if a.length() > b.length() then {
        return 1
    }
    return 0
}

// Splits at index, returning none instead of failing when out of range.
function lists_split_at_checked<T>(items: [T], index: integer) -> Option<([T], [T])> {
    if index < 0 or index > items.length() then {
        return Option.none
    }
    let pair = lists_split_at(items, index)
    return Option.some(value: pair)
}

// Replaces items[start:end] with replacement, returning a new list.
function lists_replace<T>(items: [T], start: integer, end: integer, replacement: [T]) -> [T] {
    let count = items.length()
    if start < 0 or end < start or end > count then {
        _runtime_fail("lists.replace: range out of bounds")
    }
    let mutable out: [T] = []
    let mutable i = 0
    while i < start {
        out.push(items[i])
        i += 1
    }
    let mutable r = 0
    while r < replacement.length() {
        out.push(replacement[r])
        r += 1
    }
    i = end
    while i < count {
        out.push(items[i])
        i += 1
    }
    return out
}

// Lexicographic comparison using a caller-provided element comparator.
function lists_compare_func<T>(a: [T], b: [T], compare: function(T, T) -> integer) -> integer {
    let shared = lists_min_integer(a.length(), b.length())
    let mutable i = 0
    while i < shared {
        let order = compare(a[i], b[i])
        if order < 0 then {
            return -1
        }
        if order > 0 then {
            return 1
        }
        i += 1
    }
    if a.length() < b.length() then {
        return -1
    }
    if a.length() > b.length() then {
        return 1
    }
    return 0
}

// Returns the first index whose element does not satisfy predicate, assuming
// the elements satisfying predicate form a prefix.
function lists_partition_point<T>(items: [T], predicate: function(T) -> boolean) -> integer {
    let mutable low = 0
    let mutable high = items.length()
    while low < high {
        let middle = low + (high - low) / 2
        if predicate(items[middle]) then {
            low = middle + 1
        } else {
            high = middle
        }
    }
    return low
}

function lists_strip_prefix<T>(items: [T], prefix: [T]) -> Option<[T]> {
    if not lists_starts_with(items, prefix) then {
        return Option.none
    }
    let count = items.length()
    let start = prefix.length()
    let mutable out: [T] = []
    let mutable i = start
    while i < count {
        out.push(items[i])
        i += 1
    }
    return Option.some(value: out)
}

function lists_strip_suffix<T>(items: [T], suffix: [T]) -> Option<[T]> {
    if not lists_ends_with(items, suffix) then {
        return Option.none
    }
    let count = items.length() - suffix.length()
    let mutable out: [T] = []
    let mutable i = 0
    while i < count {
        out.push(items[i])
        i += 1
    }
    return Option.some(value: out)
}

function lists_pop_if<T>(mutable items: [T], predicate: function(T) -> boolean) -> Option<T> {
    let count = items.length()
    if count == 0 then {
        return Option.none
    }
    if predicate(items[count - 1]) then {
        return lists_pop(items)
    }
    return Option.none
}

function lists_pop_first<T>(mutable items: [T]) -> Option<T> {
    return lists_remove(items, 0)
}

function lists_pop_last<T>(mutable items: [T]) -> Option<T> {
    return lists_pop(items)
}

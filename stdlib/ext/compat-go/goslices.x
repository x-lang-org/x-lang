// X standard library compatibility layer: Go slices (module goslices)
//
// Genuine implementations of the Go slices package operations on X slice
// values ([T]):
//   * iteration adapters All/Values/Backward/Chunk returning GoIterSeq /
//     GoIterSeq2 from goiter; Collect/AppendSeq/Sorted/SortedFunc/
//     SortedStableFunc consume them.
//   * sorting Sort/SortFunc/SortStableFunc/IsSorted/IsSortedFunc delegate to
//     gosort's generic heapsort and stable insertion sort.
//   * searching BinarySearch/BinarySearchFunc (lower-bound plus found flag).
//   * mutators Reverse/Compact/CompactFunc/Delete/DeleteFunc/Insert/Replace
//     update the slice in place and return it (X slices are dynamic lists;
//     Go's separate slice header reassignment maps to in-place mutation).
//   * Grow/Clip: X slices carry no observable capacity, so they validate
//     arguments and return the same slice; Clone/Repeat/Concat/... allocate.
//   * Compare/Equal/Contains/Index/Max/Min and their Func variants.

module goslices

import goiter
import gosort
import lists
import errors

function goslices_all<T>(items: [T]) -> GoIterSeq2<integer, T> {
    let mutable pairs: [(integer, T)] = []
    let mutable i = 0
    while i < items.length() {
        pairs.push((i, items[i]))
        i += 1
    }
    return goiter.seq2(pairs)
}

function goslices_values<T>(items: [T]) -> GoIterSeq<T> {
    return goiter.seq(items)
}

function goslices_backward<T>(items: [T]) -> GoIterSeq2<integer, T> {
    let mutable pairs: [(integer, T)] = []
    let mutable i = items.length() - 1
    while i >= 0 {
        pairs.push((i, items[i]))
        i -= 1
    }
    return goiter.seq2(pairs)
}

function goslices_collect<T>(seq: GoIterSeq<T>) -> [T] {
    return lists.copy(seq.items)
}

function goslices_append_seq<T>(mutable dst: [T], seq: GoIterSeq<T>) -> [T] {
    let incoming = seq.items
    let mutable i = 0
    while i < incoming.length() {
        dst.push(incoming[i])
        i += 1
    }
    return dst
}

function goslices_chunk<T>(items: [T], size: integer) -> GoIterSeq<[T]> {
    if size < 1 then {
        errors.panic("goslices.chunk: size cannot be less than 1")
    }
    let mutable chunks: [[T]] = []
    let mutable start = 0
    let count = items.length()
    while start < count {
        let mutable end = start + size
        if end > count then {
            end = count
        }
        let mutable part: [T] = []
        let mutable i = start
        while i < end {
            part.push(items[i])
            i += 1
        }
        chunks.push(part)
        start = end
    }
    return goiter.seq(chunks)
}

function goslices_clip<T>(items: [T]) -> [T] {
    // X slices have no capacity separate from length; nothing to clamp.
    return items
}

function goslices_clone<T>(items: [T]) -> [T] {
    return lists.copy(items)
}

function goslices_compact<T>(mutable items: [T]) -> [T] {
    let count = items.length()
    if count < 2 then {
        return items
    }
    let mutable write = 1
    let mutable read = 1
    while read < count {
        if items[read] != items[write - 1] then {
            items[write] = items[read]
            write += 1
        }
        read += 1
    }
    lists.truncate(items, write)
    return items
}

function goslices_compact_func<T>(mutable items: [T], equal: function(T, T) -> boolean) -> [T] {
    let count = items.length()
    if count < 2 then {
        return items
    }
    let mutable write = 1
    let mutable read = 1
    while read < count {
        if not equal(items[write - 1], items[read]) then {
            items[write] = items[read]
            write += 1
        }
        read += 1
    }
    lists.truncate(items, write)
    return items
}

function goslices_compare<T>(a: [T], b: [T]) -> integer {
    let shared = goslices_min_integer(a.length(), b.length())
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

function goslices_compare_func<T>(a: [T], b: [T], compare: function(T, T) -> integer) -> integer {
    let shared = goslices_min_integer(a.length(), b.length())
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

function goslices_concat<T>(parts: [[T]]) -> [T] {
    let mutable out: [T] = []
    let mutable p = 0
    while p < parts.length() {
        let part = parts[p]
        let mutable i = 0
        while i < part.length() {
            out.push(part[i])
            i += 1
        }
        p += 1
    }
    return out
}

function goslices_contains<T>(items: [T], target: T) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == target then {
            return true
        }
        i += 1
    }
    return false
}

function goslices_contains_func<T>(items: [T], predicate: function(T) -> boolean) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if predicate(items[i]) then {
            return true
        }
        i += 1
    }
    return false
}

function goslices_delete<T>(mutable items: [T], start: integer, end: integer) -> [T] {
    let count = items.length()
    if start < 0 or end < start or end > count then {
        errors.panic("goslices.delete: invalid slice bounds")
    }
    let mutable read = end
    let mutable write = start
    while read < count {
        items[write] = items[read]
        write += 1
        read += 1
    }
    lists.truncate(items, count - (end - start))
    return items
}

function goslices_delete_func<T>(mutable items: [T], del: function(T) -> boolean) -> [T] {
    let count = items.length()
    let mutable write = 0
    let mutable read = 0
    while read < count {
        let value = items[read]
        if not del(value) then {
            items[write] = value
            write += 1
        }
        read += 1
    }
    lists.truncate(items, write)
    return items
}

function goslices_equal<T>(a: [T], b: [T]) -> boolean {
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

function goslices_equal_func<T>(a: [T], b: [T], equal: function(T, T) -> boolean) -> boolean {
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

function goslices_grow<T>(items: [T], count: integer) -> [T] {
    if count < 0 then {
        errors.panic("goslices.grow: cannot be negative")
    }
    // Capacity is an implementation detail of dynamic X lists.
    return items
}

function goslices_index<T>(items: [T], target: T) -> integer {
    let mutable i = 0
    while i < items.length() {
        if items[i] == target then {
            return i
        }
        i += 1
    }
    return -1
}

function goslices_index_func<T>(items: [T], predicate: function(T) -> boolean) -> integer {
    let mutable i = 0
    while i < items.length() {
        if predicate(items[i]) then {
            return i
        }
        i += 1
    }
    return -1
}

function goslices_insert<T>(mutable items: [T], index: integer, values: [T]) -> [T] {
    let count = items.length()
    if index < 0 or index > count then {
        errors.panic("goslices.insert: index out of range")
    }
    let additions = lists.copy(values)
    let mutable out: [T] = []
    let mutable i = 0
    while i < index {
        out.push(items[i])
        i += 1
    }
    i = 0
    while i < additions.length() {
        out.push(additions[i])
        i += 1
    }
    i = index
    while i < count {
        out.push(items[i])
        i += 1
    }
    lists.clear(items)
    i = 0
    while i < out.length() {
        items.push(out[i])
        i += 1
    }
    return items
}

function goslices_is_sorted<T>(items: [T]) -> boolean {
    let mutable i = 1
    while i < items.length() {
        if items[i] < items[i - 1] then {
            return false
        }
        i += 1
    }
    return true
}

function goslices_is_sorted_func<T>(items: [T], compare: function(T, T) -> integer) -> boolean {
    let mutable i = 1
    while i < items.length() {
        if compare(items[i], items[i - 1]) < 0 then {
            return false
        }
        i += 1
    }
    return true
}

function goslices_max<T>(items: [T]) -> T {
    if items.length() < 1 then {
        errors.panic("goslices.max: empty list")
    }
    let mutable best = items[0]
    let mutable i = 1
    while i < items.length() {
        let value = items[i]
        if best < value then {
            best = value
        }
        i += 1
    }
    return best
}

function goslices_max_func<T>(items: [T], compare: function(T, T) -> integer) -> T {
    if items.length() < 1 then {
        errors.panic("goslices.max_func: empty list")
    }
    let mutable best = items[0]
    let mutable i = 1
    while i < items.length() {
        if compare(items[i], best) > 0 then {
            best = items[i]
        }
        i += 1
    }
    return best
}

function goslices_min<T>(items: [T]) -> T {
    if items.length() < 1 then {
        errors.panic("goslices.min: empty list")
    }
    let mutable best = items[0]
    let mutable i = 1
    while i < items.length() {
        if items[i] < best then {
            best = items[i]
        }
        i += 1
    }
    return best
}

function goslices_min_func<T>(items: [T], compare: function(T, T) -> integer) -> T {
    if items.length() < 1 then {
        errors.panic("goslices.min_func: empty list")
    }
    let mutable best = items[0]
    let mutable i = 1
    while i < items.length() {
        if compare(items[i], best) < 0 then {
            best = items[i]
        }
        i += 1
    }
    return best
}

function goslices_repeat<T>(items: [T], count: integer) -> [T] {
    if count < 0 then {
        errors.panic("goslices.repeat: count cannot be negative")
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

function goslices_replace<T>(mutable items: [T], start: integer, end: integer, replacement: [T]) -> [T] {
    let count = items.length()
    if start < 0 or end < start or end > count then {
        errors.panic("goslices.replace: invalid slice bounds")
    }
    let addition = lists.copy(replacement)
    let mutable out: [T] = []
    let mutable i = 0
    while i < start {
        out.push(items[i])
        i += 1
    }
    i = 0
    while i < addition.length() {
        out.push(addition[i])
        i += 1
    }
    i = end
    while i < count {
        out.push(items[i])
        i += 1
    }
    lists.clear(items)
    i = 0
    while i < out.length() {
        items.push(out[i])
        i += 1
    }
    return items
}

function goslices_reverse<T>(mutable items: [T]) {
    let mutable i = 0
    let mutable j = items.length() - 1
    while i < j {
        let saved = items[i]
        items[i] = items[j]
        items[j] = saved
        i += 1
        j -= 1
    }
}

function goslices_sort<T>(mutable items: [T]) {
    let less = function (i: integer, j: integer) -> boolean {
        return items[i] < items[j]
    }
    gosort.slice(items, less)
}

function goslices_sort_func<T>(mutable items: [T], compare: function(T, T) -> integer) {
    let less = function (i: integer, j: integer) -> boolean {
        return compare(items[i], items[j]) < 0
    }
    gosort.slice(items, less)
}

function goslices_sort_stable_func<T>(mutable items: [T], compare: function(T, T) -> integer) {
    let less = function (i: integer, j: integer) -> boolean {
        return compare(items[i], items[j]) < 0
    }
    gosort.slice_stable(items, less)
}

function goslices_sorted<T>(seq: GoIterSeq<T>) -> [T] {
    let mutable out = goslices_collect(seq)
    goslices_sort(out)
    return out
}

function goslices_sorted_func<T>(seq: GoIterSeq<T>, compare: function(T, T) -> integer) -> [T] {
    let mutable out = goslices_collect(seq)
    goslices_sort_func(out, compare)
    return out
}

function goslices_sorted_stable_func<T>(seq: GoIterSeq<T>, compare: function(T, T) -> integer) -> [T] {
    let mutable out = goslices_collect(seq)
    goslices_sort_stable_func(out, compare)
    return out
}

function goslices_binary_search<T>(items: [T], target: T) -> (integer, boolean) {
    let count = items.length()
    let mutable low = 0
    let mutable high = count
    while low < high {
        let middle = low + (high - low) / 2
        if items[middle] < target then {
            low = middle + 1
        } else {
            high = middle
        }
    }
    let found = low < count and items[low] == target
    return (low, found)
}

function goslices_binary_search_func<T, U>(items: [T], target: U, compare: function(T, U) -> integer) -> (integer, boolean) {
    let count = items.length()
    let mutable low = 0
    let mutable high = count
    while low < high {
        let middle = low + (high - low) / 2
        if compare(items[middle], target) < 0 then {
            low = middle + 1
        } else {
            high = middle
        }
    }
    let found = low < count and compare(items[low], target) == 0
    return (low, found)
}

function goslices_min_integer(a: integer, b: integer) -> integer {
    if a < b then {
        return a
    }
    return b
}

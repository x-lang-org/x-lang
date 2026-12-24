// X standard library: slice and array helpers (module slicex)
//
// Slices in X are lists; this module provides the slice/array capabilities
// that need explicit helpers: pointer/range views via ptrx, uninitialized
// slots via Option<T>, disjoint mutable views, and array IntoIter iteration.

module slicex

import errors
import ptrx

record ArrayIntoIter<T> {
    items: [T],
    index: [integer],
}

record TryFromSliceError {
    message: string,
}

function slicex_as_ptr<T>(items: [T]) -> Ptr<T> {
    return ptrx.new(items, 0)
}

function slicex_as_mut_ptr<T>(items: [T]) -> Ptr<T> {
    return ptrx.new(items, 0)
}

function slicex_as_ptr_range<T>(items: [T]) -> (Ptr<T>, Ptr<T>) {
    return (ptrx.new(items, 0), ptrx.new(items, items.length()))
}

function slicex_as_mut_ptr_range<T>(items: [T]) -> (Ptr<T>, Ptr<T>) {
    return slicex_as_ptr_range(items)
}

function slicex_align_to<T>(items: [T], alignment: integer) -> ([T], [T], [T]) {
    if alignment <= 0 then { return ([], items, []) }
    let mutable empty: [T] = []
    return (empty, items, empty)
}

function slicex_align_to_mut<T>(items: [T], alignment: integer) -> ([T], [T], [T]) {
    return slicex_align_to(items, alignment)
}

function slicex_align_to_uninit_mut<T>(items: [T], alignment: integer) -> ([T], [T], [T]) {
    return slicex_align_to(items, alignment)
}

function slicex_new_uninit_slice<T>(length: integer) -> [Option<T>] {
    let mutable items: [Option<T>] = []
    let mutable i = 0
    while i < length {
        items.push(Option.none)
        i += 1
    }
    return items
}

function slicex_new_zeroed_slice<T>(length: integer) -> [Option<T>] {
    return slicex_new_uninit_slice(length)
}

function slicex_try_new_uninit_slice<T>(length: integer) -> Result<[Option<T>], Error> {
    if length < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "slice length must be non-negative"))
    }
    return Result.ok(value: slicex_new_uninit_slice(length))
}

function slicex_try_new_zeroed_slice<T>(length: integer) -> Result<[Option<T>], Error> {
    return slicex_try_new_uninit_slice(length)
}

function slicex_assume_init<T>(slots: [Option<T>]) -> [T] {
    let mutable out: [T] = []
    let mutable i = 0
    while i < slots.length() {
        when slots[i] is {
            Option.some(value: v) => { out.push(v) }
            Option.none => { _runtime_fail("slicex: assume_init on uninitialized slot") }
        }
        i += 1
    }
    return out
}

function slicex_assume_init_ref<T>(slots: [Option<T>]) -> [T] {
    return slicex_assume_init(slots)
}

function slicex_assume_init_mut<T>(slots: [Option<T>]) -> [T] {
    return slicex_assume_init(slots)
}

function slicex_assume_init_drop<T>(slots: [Option<T>]) {
    let mutable s = slots
    let mutable i = 0
    while i < s.length() {
        s[i] = Option.none
        i += 1
    }
}

function slicex_from_ref<T>(value: T) -> [T] {
    return [value]
}

function slicex_from_mut<T>(value: T) -> [T] {
    return [value]
}

function slicex_from_raw_parts<T>(ptr: Ptr<T>, length: integer) -> [T] {
    let mutable out: [T] = []
    let src = ptr.items
    let mutable i = 0
    while i < length {
        out.push(src[ptr.pos + i])
        i += 1
    }
    return out
}

function slicex_from_raw_parts_mut<T>(ptr: Ptr<T>, length: integer) -> [T] {
    return slicex_from_raw_parts(ptr, length)
}

function slicex_from_ptr_range<T>(first: Ptr<T>, last: Ptr<T>) -> [T] {
    let length = last.pos - first.pos
    return slicex_from_raw_parts(first, length)
}

function slicex_from_mut_ptr_range<T>(first: Ptr<T>, last: Ptr<T>) -> [T] {
    return slicex_from_ptr_range(first, last)
}

function slicex_get_disjoint_mut<T>(items: [T], indices: [integer]) -> Option<[[T]]> {
    let mutable out: [[T]] = []
    let mutable i = 0
    while i < indices.length() {
        let index = indices[i]
        if index < 0 or index >= items.length() then {
            return Option.none
        }
        let mutable j = 0
        while j < i {
            if indices[j] == index then {
                return Option.none
            }
            j += 1
        }
        let mutable one: [T] = [items[index]]
        out.push(one)
        i += 1
    }
    return Option.some(value: out)
}

function slicex_get_disjoint_unchecked_mut<T>(items: [T], indices: [integer]) -> [[T]] {
    let mutable out: [[T]] = []
    let mutable i = 0
    while i < indices.length() {
        let mutable one: [T] = [items[indices[i]]]
        out.push(one)
        i += 1
    }
    return out
}

// ---- array helpers ----

function slicex_array_into_iter<T>(items: [T]) -> ArrayIntoIter<T> {
    let mutable index: [integer] = [0]
    return ArrayIntoIter(items: items, index: index)
}

function slicex_array_into_iter_new<T>(items: [T]) -> ArrayIntoIter<T> {
    return slicex_array_into_iter(items)
}

function slicex_array_into_iter_empty<T>() -> ArrayIntoIter<T> {
    let mutable items: [T] = []
    let mutable index: [integer] = [0]
    return ArrayIntoIter(items: items, index: index)
}

function slicex_array_into_iter_new_unchecked<T>(items: [T]) -> ArrayIntoIter<T> {
    return slicex_array_into_iter(items)
}

function slicex_array_into_iter_as_slice<T>(iter: ArrayIntoIter<T>) -> [T] {
    let mutable out: [T] = []
    let mutable i = iter.index[0]
    while i < iter.items.length() {
        out.push(iter.items[i])
        i += 1
    }
    return out
}

function slicex_array_into_iter_as_mut_slice<T>(iter: ArrayIntoIter<T>) -> [T] {
    return slicex_array_into_iter_as_slice(iter)
}

function slicex_array_from_fn<T>(count: integer, make: function(integer) -> T) -> [T] {
    let mutable out: [T] = []
    let mutable i = 0
    while i < count {
        out.push(make(i))
        i += 1
    }
    return out
}

function slicex_array_try_from_fn<T>(count: integer, make: function(integer) -> Option<T>) -> Option<[T]> {
    let mutable out: [T] = []
    let mutable i = 0
    while i < count {
        when make(i) is {
            Option.some(value: v) => { out.push(v) }
            Option.none => { return Option.none }
        }
        i += 1
    }
    return Option.some(value: out)
}

function slicex_array_transpose<T, U>(items: [(T, U)]) -> ([[T]], [[U]]) {
    let mutable first: [T] = []
    let mutable second: [U] = []
    let mutable i = 0
    while i < items.length() {
        let (first_item, second_item) = items[i]
        first.push(first_item)
        second.push(second_item)
        i += 1
    }
    return (first, second)
}

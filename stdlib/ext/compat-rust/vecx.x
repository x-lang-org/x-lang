// X standard library: capacity-tracking dynamic arrays (module vecx)
//
// X lists grow automatically and have no observable capacity.  VecEx<T>
// wraps a list with a shared capacity counter [capacity] and implements the
// Rust Vec capacity API: with_capacity/new_in/try_with_capacity_in, reserve,
// reserve_exact, try_reserve(_exact), shrink_to, shrink_to_fit, try_shrink_*,
// capacity and growth accounting on push/insert/extend.  The element storage
// is the underlying X list in VecEx.items.

module vecx

import errors
import lists

record VecEx<T> {
    items: [T],
    capacity: [integer],
}

function vecx_new<T>() -> VecEx<T> {
    let mutable items: [T] = []
    let mutable capacity: [integer] = [0]
    return VecEx(items: items, capacity: capacity)
}

function vecx_with_capacity<T>(cap: integer) -> VecEx<T> {
    if cap < 0 then { _runtime_fail("vecx: negative capacity") }
    let mutable items: [T] = []
    let mutable capacity: [integer] = [cap]
    return VecEx(items: items, capacity: capacity)
}

function vecx_new_in<T>() -> VecEx<T> {
    return vecx_new()
}

function vecx_with_capacity_in<T>(cap: integer) -> VecEx<T> {
    return vecx_with_capacity(cap)
}

function vecx_try_with_capacity_in<T>(cap: integer) -> Result<VecEx<T>, Error> {
    if cap < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "vecx: negative capacity"))
    }
    return Result.ok(value: vecx_with_capacity(cap))
}

function vecx_len<T>(v: VecEx<T>) -> integer {
    return v.items.length()
}

function vecx_is_empty<T>(v: VecEx<T>) -> boolean {
    return v.items.length() == 0
}

function vecx_capacity<T>(v: VecEx<T>) -> integer {
    return v.capacity[0]
}

function vecx_grow_to<T>(v: VecEx<T>, needed: integer) {
    let mutable c = v.capacity
    if needed > c[0] then {
        let mutable next = c[0] * 2
        if next < needed then { next = needed }
        if next < 4 then { next = 4 }
        c[0] = next
    }
}

function vecx_push<T>(v: VecEx<T>, value: T) {
    let mutable items = v.items
    items.push(value)
    vecx_grow_to(v, items.length())
}

function vecx_pop<T>(v: VecEx<T>) -> Option<T> {
    let mutable items = v.items
    return lists.pop(items)
}

function vecx_clear<T>(v: VecEx<T>) {
    let mutable items = v.items
    lists.clear(items)
}

function vecx_get<T>(v: VecEx<T>, index: integer) -> Option<T> {
    return lists.get(v.items, index)
}

function vecx_first<T>(v: VecEx<T>) -> Option<T> {
    return lists.first(v.items)
}

function vecx_last<T>(v: VecEx<T>) -> Option<T> {
    return lists.last(v.items)
}

function vecx_insert<T>(v: VecEx<T>, index: integer, value: T) {
    let mutable items = v.items
    lists.insert(items, index, value)
    vecx_grow_to(v, items.length())
}

function vecx_remove<T>(v: VecEx<T>, index: integer) -> Option<T> {
    let mutable items = v.items
    return lists.remove(items, index)
}

function vecx_swap_remove<T>(v: VecEx<T>, index: integer) -> Option<T> {
    let mutable items = v.items
    return lists.swap_remove(items, index)
}

function vecx_extend<T>(v: VecEx<T>, other: [T]) {
    let mutable items = v.items
    lists.extend(items, other)
    vecx_grow_to(v, items.length())
}

function vecx_truncate<T>(v: VecEx<T>, length: integer) {
    let mutable items = v.items
    lists.truncate(items, length)
}

function vecx_resize<T>(v: VecEx<T>, length: integer, value: T) {
    let mutable items = v.items
    lists.resize(items, length, value)
    if items.length() > v.capacity[0] then {
        let mutable c = v.capacity
        c[0] = items.length()
    }
}

function vecx_reserve<T>(v: VecEx<T>, additional: integer) {
    let mutable c = v.capacity
    let target = v.items.length() + additional
    if target > c[0] then { c[0] = target }
}

function vecx_reserve_exact<T>(v: VecEx<T>, additional: integer) {
    vecx_reserve(v, additional)
}

function vecx_try_reserve<T>(v: VecEx<T>, additional: integer) -> Result<unit, Error> {
    if additional < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "vecx: negative reserve"))
    }
    vecx_reserve(v, additional)
    return Result.ok(value: ())
}

function vecx_try_reserve_exact<T>(v: VecEx<T>, additional: integer) -> Result<unit, Error> {
    return vecx_try_reserve(v, additional)
}

function vecx_shrink_to_fit<T>(v: VecEx<T>) {
    let mutable c = v.capacity
    c[0] = v.items.length()
}

function vecx_shrink_to<T>(v: VecEx<T>, min_capacity: integer) {
    let mutable c = v.capacity
    let mut_target = v.items.length()
    let mutable target = mut_target
    if min_capacity > target then { target = min_capacity }
    if target < c[0] then { c[0] = target }
}

function vecx_try_shrink_to_fit<T>(v: VecEx<T>) -> Result<unit, Error> {
    vecx_shrink_to_fit(v)
    return Result.ok(value: ())
}

function vecx_try_shrink_to<T>(v: VecEx<T>, min_capacity: integer) -> Result<unit, Error> {
    vecx_shrink_to(v, min_capacity)
    return Result.ok(value: ())
}

function vecx_set_len<T>(v: VecEx<T>, new_len: integer) {
    let n = v.items.length()
    if new_len < 0 or new_len > n then {
        _runtime_fail("vecx: set_len beyond initialized length")
    }
    vecx_truncate(v, new_len)
}

function vecx_split_off<T>(v: VecEx<T>, index: integer) -> VecEx<T> {
    let mutable items = v.items
    let tail = lists.split_off(items, index)
    return VecEx(items: tail, capacity: [tail.length()])
}

function vecx_split_off_mut<T>(v: VecEx<T>, index: integer) -> VecEx<T> {
    return vecx_split_off(v, index)
}

function vecx_as_slice<T>(v: VecEx<T>) -> [T] {
    return lists.copy(v.items)
}

function vecx_as_mut_slice<T>(v: VecEx<T>) -> [T] {
    return v.items
}

function vecx_into_boxed_slice<T>(v: VecEx<T>) -> [T] {
    return lists.copy(v.items)
}

function vecx_to_vec<T>(v: VecEx<T>) -> [T] {
    return lists.copy(v.items)
}

function vecx_into_chunks<T>(v: VecEx<T>, size: integer) -> [[T]] {
    return lists.chunk(v.items, size)
}

function vecx_from_fn<T>(count: integer, generator: function(integer) -> T) -> VecEx<T> {
    let v = vecx_with_capacity(count)
    let mutable i = 0
    while i < count {
        vecx_push(v, generator(i))
        i = i + 1
    }
    return v
}

function vecx_push_within_capacity<T>(v: VecEx<T>, value: T) -> Result<unit, T> {
    if v.items.length() >= v.capacity[0] then {
        return Result.error(problem: value)
    }
    vecx_push(v, value)
    return Result.ok(value: ())
}

function vecx_retain<T>(v: VecEx<T>, predicate: function(T) -> boolean) {
    let mutable items = v.items
    lists.retain(items, predicate)
}

function vecx_append<T>(v: VecEx<T>, other: VecEx<T>) {
    let mutable dst = v.items
    let mutable src = other.items
    lists.extend(dst, src)
    lists.clear(src)
    vecx_grow_to(v, dst.length())
}

function vecx_drain<T>(v: VecEx<T>, start: integer, end: integer) -> [T] {
    let mutable items = v.items
    return lists.drain(items, start, end)
}

function vecx_pop_if<T>(v: VecEx<T>, predicate: function(T) -> boolean) -> Option<T> {
    let mutable items = v.items
    return lists.pop_if(items, predicate)
}

function vecx_extract_if<T>(v: VecEx<T>, predicate: function(T) -> boolean) {
    let mutable items = v.items
    lists.delete_func(items, predicate)
}

// X standard library: lazy iterator types and concrete adapters (module iterators)
//
// This module provides concrete lazy iterator records for lists and integer
// ranges, the adapters take/skip/enumerate/zip/chain, and concrete aggregation
// functions.  The language now supports first-class function values, but the
// callback-based adapters (map, filter, fold, any, all) have not yet been
// migrated into this module.

module iterators

import errors

record Iterator<T> {
    items: [T],
    index: integer,
    end: integer,
}

record EnumerateIterator<T> {
    items: [T],
    index: integer,
    end: integer,
    position: integer,
}

record ZipIterator<A, B> {
    left_items: [A],
    left_index: integer,
    left_end: integer,
    right_items: [B],
    right_index: integer,
    right_end: integer,
}

record RangeIterator {
    current: integer,
    stop: integer,
    step: integer,
    limited: boolean,
    remaining: integer,
}

function iterators_min_integer(a: integer, b: integer) -> integer {
    if a < b then {
        return a
    }
    return b
}

function iterators_from_list<T>(items: [T]) -> Iterator<T> {
    return Iterator(items: items, index: 0, end: items.length())
}

function iterators_empty<T>() -> Iterator<T> {
    return Iterator(items: [], index: 0, end: 0)
}

function iterators_next<T>(mutable it: Iterator<T>) -> Option<T> {
    if it.index >= it.end then {
        return Option.none
    }
    let value = it.items[it.index]
    it.index += 1
    return Option.some(value: value)
}

function iterators_take<T>(it: Iterator<T>, count: integer) -> Iterator<T> {
    if count < 0 then {
        errors.panic("iterators.take: count must not be negative")
    }
    let available = it.end - it.index
    let taken = iterators_min_integer(count, available)
    return Iterator(items: it.items, index: it.index, end: it.index + taken)
}

function iterators_skip<T>(it: Iterator<T>, count: integer) -> Iterator<T> {
    if count < 0 then {
        errors.panic("iterators.skip: count must not be negative")
    }
    let available = it.end - it.index
    let skipped = iterators_min_integer(count, available)
    return Iterator(items: it.items, index: it.index + skipped, end: it.end)
}

function iterators_chain<T>(first: Iterator<T>, second: Iterator<T>) -> Iterator<T> {
    let mutable items: [T] = []
    let mutable index = first.index
    while index < first.end {
        items.push(first.items[index])
        index += 1
    }
    index = second.index
    while index < second.end {
        items.push(second.items[index])
        index += 1
    }
    return Iterator(items: items, index: 0, end: items.length())
}

function iterators_collect_list<T>(mutable it: Iterator<T>) -> [T] {
    let mutable out: [T] = []
    while true {
        let next_value = iterators_next(it)
        when next_value is {
            Option.some(value: value) => {
                out.push(value)
            }
            Option.none => {
                break
            }
        }
    }
    return out
}

function iterators_count<T>(mutable it: Iterator<T>) -> integer {
    let mutable count = 0
    while true {
        let next_value = iterators_next(it)
        when next_value is {
            Option.some(value: value) => {
                count += 1
            }
            Option.none => {
                break
            }
        }
    }
    return count
}

function iterators_sum_integers(mutable it: Iterator<integer>) -> integer {
    let mutable total = 0
    while true {
        let next_value = iterators_next(it)
        when next_value is {
            Option.some(value: value) => {
                total += value
            }
            Option.none => {
                break
            }
        }
    }
    return total
}

function iterators_sum_floats(mutable it: Iterator<float>) -> float {
    let mutable total = 0.0
    while true {
        let next_value = iterators_next(it)
        when next_value is {
            Option.some(value: value) => {
                total += value
            }
            Option.none => {
                break
            }
        }
    }
    return total
}

function iterators_enumerate<T>(it: Iterator<T>) -> EnumerateIterator<T> {
    return EnumerateIterator(
        items: it.items,
        index: it.index,
        end: it.end,
        position: 0)
}

function iterators_next_enumerated<T>(mutable it: EnumerateIterator<T>) -> Option<(integer, T)> {
    if it.index >= it.end then {
        return Option.none
    }
    let value = it.items[it.index]
    let position = it.position
    it.index += 1
    it.position += 1
    return Option.some(value: (position, value))
}

function iterators_collect_enumerated<T>(mutable it: EnumerateIterator<T>) -> [(integer, T)] {
    let mutable out: [(integer, T)] = []
    while true {
        let next_value = iterators_next_enumerated(it)
        when next_value is {
            Option.some(value: pair) => {
                out.push(pair)
            }
            Option.none => {
                break
            }
        }
    }
    return out
}

function iterators_zip<A, B>(left: Iterator<A>, right: Iterator<B>) -> ZipIterator<A, B> {
    return ZipIterator(
        left_items: left.items,
        left_index: left.index,
        left_end: left.end,
        right_items: right.items,
        right_index: right.index,
        right_end: right.end)
}

function iterators_next_zipped<A, B>(mutable it: ZipIterator<A, B>) -> Option<(A, B)> {
    if it.left_index >= it.left_end or it.right_index >= it.right_end then {
        return Option.none
    }
    let left_value = it.left_items[it.left_index]
    let right_value = it.right_items[it.right_index]
    it.left_index += 1
    it.right_index += 1
    return Option.some(value: (left_value, right_value))
}

function iterators_collect_zipped<A, B>(mutable it: ZipIterator<A, B>) -> [(A, B)] {
    let mutable out: [(A, B)] = []
    while true {
        let next_value = iterators_next_zipped(it)
        when next_value is {
            Option.some(value: pair) => {
                out.push(pair)
            }
            Option.none => {
                break
            }
        }
    }
    return out
}

function iterators_from_range(start: integer, stop: integer, step: integer = 1) -> RangeIterator {
    if step == 0 then {
        errors.panic("iterators.from_range: step must not be zero")
    }
    return RangeIterator(
        current: start,
        stop: stop,
        step: step,
        limited: false,
        remaining: 0)
}

function iterators_take_range(it: RangeIterator, count: integer) -> RangeIterator {
    if count < 0 then {
        errors.panic("iterators.take_range: count must not be negative")
    }
    let mutable limit = count
    if it.limited and it.remaining < limit then {
        limit = it.remaining
    }
    return RangeIterator(
        current: it.current,
        stop: it.stop,
        step: it.step,
        limited: true,
        remaining: limit)
}

function iterators_next_range(mutable it: RangeIterator) -> Option<integer> {
    if it.limited and it.remaining <= 0 then {
        return Option.none
    }
    if it.step > 0 then {
        if it.current >= it.stop then {
            return Option.none
        }
    } else {
        if it.current <= it.stop then {
            return Option.none
        }
    }
    let value = it.current
    it.current += it.step
    if it.limited then {
        it.remaining -= 1
    }
    return Option.some(value: value)
}

function iterators_collect_range(mutable it: RangeIterator) -> [integer] {
    let mutable out: [integer] = []
    while true {
        let next_value = iterators_next_range(it)
        when next_value is {
            Option.some(value: value) => {
                out.push(value)
            }
            Option.none => {
                break
            }
        }
    }
    return out
}

function iterators_filter<T>(it: Iterator<T>, predicate: function(T) -> boolean) -> Iterator<T> {
    let mutable out: [T] = []
    let mutable current = it
    while true {
        let next_value = iterators_next(current)
        when next_value is {
            Option.some(value: v) => {
                if predicate(v) then {
                    out.push(v)
                }
            }
            Option.none => { break }
        }
    }
    return Iterator(items: out, index: 0, end: out.length())
}

function iterators_map<T, U>(it: Iterator<T>, transform: function(T) -> U) -> Iterator<U> {
    let mutable out: [U] = []
    let mutable current = it
    while true {
        let next_value = iterators_next(current)
        when next_value is {
            Option.some(value: v) => { out.push(transform(v)) }
            Option.none => { break }
        }
    }
    return Iterator(items: out, index: 0, end: out.length())
}

function iterators_fold<T, A>(it: Iterator<T>, initial: A, combine: function(A, T) -> A) -> A {
    let mutable acc = initial
    let mutable current = it
    while true {
        let next_value = iterators_next(current)
        when next_value is {
            Option.some(value: v) => { acc = combine(acc, v) }
            Option.none => { break }
        }
    }
    return acc
}

function iterators_any<T>(it: Iterator<T>, predicate: function(T) -> boolean) -> boolean {
    let mutable current = it
    while true {
        let next_value = iterators_next(current)
        when next_value is {
            Option.some(value: v) => {
                if predicate(v) then { return true }
            }
            Option.none => { return false }
        }
    }
    return false
}

function iterators_all<T>(it: Iterator<T>, predicate: function(T) -> boolean) -> boolean {
    let mutable current = it
    while true {
        let next_value = iterators_next(current)
        when next_value is {
            Option.some(value: v) => {
                if not predicate(v) then { return false }
            }
            Option.none => { return true }
        }
    }
    return true
}

function iterators_find<T>(it: Iterator<T>, predicate: function(T) -> boolean) -> Option<T> {
    let mutable current = it
    while true {
        let next_value = iterators_next(current)
        when next_value is {
            Option.some(value: v) => {
                if predicate(v) then { return Option.some(value: v) }
            }
            Option.none => { return Option.none }
        }
    }
    return Option.none
}

function iterators_position<T>(it: Iterator<T>, predicate: function(T) -> boolean) -> Option<integer> {
    let mutable index = 0
    let mutable current = it
    while true {
        let next_value = iterators_next(current)
        when next_value is {
            Option.some(value: v) => {
                if predicate(v) then { return Option.some(value: index) }
                index += 1
            }
            Option.none => { return Option.none }
        }
    }
    return Option.none
}

function iterators_last<T>(it: Iterator<T>) -> Option<T> {
    let mutable last_value = Option.none
    let mutable current = it
    while true {
        let next_value = iterators_next(current)
        when next_value is {
            Option.some(value: v) => { last_value = Option.some(value: v) }
            Option.none => { break }
        }
    }
    return last_value
}

function iterators_nth<T>(it: Iterator<T>, position: integer) -> Option<T> {
    if position < 0 then { return Option.none }
    let mutable current = it
    let mutable index = 0
    while true {
        let next_value = iterators_next(current)
        when next_value is {
            Option.some(value: v) => {
                if index == position then { return Option.some(value: v) }
                index += 1
            }
            Option.none => { return Option.none }
        }
    }
    return Option.none
}

function iterators_rev_from_list<T>(items: [T]) -> Iterator<T> {
    let mutable reversed: [T] = []
    let mutable index = items.length() - 1
    while index >= 0 {
        reversed.push(items[index])
        index -= 1
    }
    return Iterator(items: reversed, index: 0, end: reversed.length())
}

function iterators_step_by<T>(it: Iterator<T>, step: integer) -> Iterator<T> {
    if step <= 0 then { errors.panic("iterators.step_by: step must be positive") }
    let mutable out: [T] = []
    let mutable current = it
    let mutable index = 0
    while true {
        let next_value = iterators_next(current)
        when next_value is {
            Option.some(value: v) => {
                if index % step == 0 then { out.push(v) }
                index += 1
            }
            Option.none => { break }
        }
    }
    return Iterator(items: out, index: 0, end: out.length())
}

function iterators_take_while<T>(it: Iterator<T>, predicate: function(T) -> boolean) -> Iterator<T> {
    let mutable out: [T] = []
    let mutable current = it
    while true {
        let next_value = iterators_next(current)
        when next_value is {
            Option.some(value: v) => {
                if not predicate(v) then { break }
                out.push(v)
            }
            Option.none => { break }
        }
    }
    return Iterator(items: out, index: 0, end: out.length())
}

function iterators_skip_while<T>(it: Iterator<T>, predicate: function(T) -> boolean) -> Iterator<T> {
    let mutable out: [T] = []
    let mutable current = it
    let mutable skipping = true
    while true {
        let next_value = iterators_next(current)
        when next_value is {
            Option.some(value: v) => {
                if skipping and predicate(v) then {
                } else {
                    skipping = false
                    out.push(v)
                }
            }
            Option.none => { break }
        }
    }
    return Iterator(items: out, index: 0, end: out.length())
}

function iterators_reduce<T>(it: Iterator<T>, combine: function(T, T) -> T) -> Option<T> {
    let mutable current = it
    let first = iterators_next(current)
    when first is {
        Option.some(value: v) => {
            let mutable acc = v
            while true {
                let next_value = iterators_next(current)
                when next_value is {
                    Option.some(value: x) => { acc = combine(acc, x) }
                    Option.none => { return Option.some(value: acc) }
                }
            }
            return Option.some(value: acc)
        }
        Option.none => { return Option.none }
    }
    return Option.none
}

function iterators_flatten<T>(items: [Iterator<T>]) -> Iterator<T> {
    let mutable out: [T] = []
    let mutable i = 0
    while i < items.length() {
        let mutable current = items[i]
        while true {
            let next_value = iterators_next(current)
            when next_value is {
                Option.some(value: v) => { out.push(v) }
                Option.none => { break }
            }
        }
        i += 1
    }
    return Iterator(items: out, index: 0, end: out.length())
}

function iterators_fuse<T>(it: Iterator<T>) -> Iterator<T> {
    return it
}

function iterators_collect_zip<T>(left: [T], right: [T]) -> [(T, T)] {
    let mutable out: [(T, T)] = []
    let mutable n = left.length()
    if right.length() < n then { n = right.length() }
    let mutable i = 0
    while i < n {
        out.push((left[i], right[i]))
        i += 1
    }
    return out
}

function iterators_cycle<T>(it: Iterator<T>, times: integer) -> Iterator<T> {
    let mutable out: [T] = []
    let mutable current = it
    let mutable base: [T] = []
    while true {
        let next_value = iterators_next(current)
        when next_value is {
            Option.some(value: v) => { base.push(v); out.push(v) }
            Option.none => { break }
        }
    }
    let mutable t = 1
    while t < times {
        let mutable i = 0
        while i < base.length() {
            out.push(base[i])
            i += 1
        }
        t += 1
    }
    return Iterator(items: out, index: 0, end: out.length())
}

// Maps each element to an optional value and keeps only present values.
function iterators_filter_map<T, U>(it: Iterator<T>, transform: function(T) -> Option<U>) -> Iterator<U> {
    let mutable out: [U] = []
    let mutable current = it
    while true {
        let next_value = iterators_next(current)
        when next_value is {
            Option.some(value: v) => {
                let mapped = transform(v)
                when mapped is {
                    Option.some(value: u) => { out.push(u) }
                    Option.none => { }
                }
            }
            Option.none => { break }
        }
    }
    return Iterator(items: out, index: 0, end: out.length())
}

function iterators_for_each<T>(it: Iterator<T>, action: function(T) -> unit) {
    let mutable current = it
    while true {
        let next_value = iterators_next(current)
        when next_value is {
            Option.some(value: v) => { action(v) }
            Option.none => { break }
        }
    }
}

function iterators_product_integers(mutable it: Iterator<integer>) -> integer {
    let mutable product = 1
    while true {
        let next_value = iterators_next(it)
        when next_value is {
            Option.some(value: v) => { product *= v }
            Option.none => { break }
        }
    }
    return product
}

function iterators_sum_option_integers(mutable it: Iterator<integer>) -> Option<integer> {
    let mutable total = 0
    let mutable seen = false
    while true {
        let next_value = iterators_next(it)
        when next_value is {
            Option.some(value: v) => {
                total += v
                seen = true
            }
            Option.none => { break }
        }
    }
    if not seen then {
        return Option.none
    }
    return Option.some(value: total)
}

function iterators_min_integers(mutable it: Iterator<integer>) -> Option<integer> {
    let mutable best = 0
    let mutable seen = false
    while true {
        let next_value = iterators_next(it)
        when next_value is {
            Option.some(value: v) => {
                if not seen or v < best then {
                    best = v
                    seen = true
                }
            }
            Option.none => { break }
        }
    }
    if not seen then { return Option.none }
    return Option.some(value: best)
}

function iterators_max_integers(mutable it: Iterator<integer>) -> Option<integer> {
    let mutable best = 0
    let mutable seen = false
    while true {
        let next_value = iterators_next(it)
        when next_value is {
            Option.some(value: v) => {
                if not seen or v > best then {
                    best = v
                    seen = true
                }
            }
            Option.none => { break }
        }
    }
    if not seen then { return Option.none }
    return Option.some(value: best)
}

function iterators_min_floats(mutable it: Iterator<float>) -> Option<float> {
    let mutable best = 0.0
    let mutable seen = false
    while true {
        let next_value = iterators_next(it)
        when next_value is {
            Option.some(value: v) => {
                if v == v and (not seen or v < best) then {
                    best = v
                    seen = true
                }
            }
            Option.none => { break }
        }
    }
    if not seen then { return Option.none }
    return Option.some(value: best)
}

function iterators_max_floats(mutable it: Iterator<float>) -> Option<float> {
    let mutable best = 0.0
    let mutable seen = false
    while true {
        let next_value = iterators_next(it)
        when next_value is {
            Option.some(value: v) => {
                if v == v and (not seen or v > best) then {
                    best = v
                    seen = true
                }
            }
            Option.none => { break }
        }
    }
    if not seen then { return Option.none }
    return Option.some(value: best)
}

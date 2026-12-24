// X standard library: range types and iterators (module rangex)
//
// Models core/std::ops range structs and core/std::range range iterators with
// real contains/is_empty/iteration operations over integer bounds.

module rangex

import errors

record Range {
    start: integer,
    end: integer,
}

record RangeInclusive {
    start: integer,
    end: integer,
}

record RangeFrom {
    start: integer,
}

record RangeTo {
    end: integer,
}

record RangeToInclusive {
    end: integer,
}

record RangeFull {
    marker: integer,
}

record RangeIter {
    state: [integer],
    end: integer,
    inclusive_end: boolean,
}

record RangeInclusiveIter {
    state: [integer],
    end: integer,
}

record RangeFromIter {
    state: [integer],
}

function rangex_range_new(start: integer, end: integer) -> Range {
    return Range(start: start, end: end)
}

function rangex_range_contains(range: Range, value: integer) -> boolean {
    return value >= range.start and value < range.end
}

function rangex_range_is_empty(range: Range) -> boolean {
    return range.start >= range.end
}

function rangex_range_iter(range: Range) -> RangeIter {
    let mutable state: [integer] = [range.start, 0]
    return RangeIter(state: state, end: range.end, inclusive_end: false)
}

function rangex_range_from_contains(range: RangeFrom, value: integer) -> boolean {
    return value >= range.start
}

function rangex_range_from_iter(range: RangeFrom) -> RangeFromIter {
    let mutable state: [integer] = [range.start, 0]
    return RangeFromIter(state: state)
}

function rangex_range_to_contains(range: RangeTo, value: integer) -> boolean {
    return value < range.end
}

function rangex_range_to_inclusive_contains(range: RangeToInclusive, value: integer) -> boolean {
    return value <= range.end
}

function rangex_range_inclusive_new(start: integer, end: integer) -> RangeInclusive {
    return RangeInclusive(start: start, end: end)
}

function rangex_range_inclusive_start(range: RangeInclusive) -> integer {
    return range.start
}

function rangex_range_inclusive_end(range: RangeInclusive) -> integer {
    return range.end
}

function rangex_range_inclusive_into_inner(range: RangeInclusive) -> (integer, integer) {
    return (range.start, range.end)
}

function rangex_range_inclusive_contains(range: RangeInclusive, value: integer) -> boolean {
    return value >= range.start and value <= range.end
}

function rangex_range_inclusive_is_empty(range: RangeInclusive) -> boolean {
    return range.start > range.end
}

function rangex_range_inclusive_iter(range: RangeInclusive) -> RangeInclusiveIter {
    let mutable state: [integer] = [range.start, 0]
    return RangeInclusiveIter(state: state, end: range.end)
}

function rangex_range_full_new() -> RangeFull {
    return RangeFull(marker: 0)
}

function rangex_range_iter_next(iter: RangeIter) -> Option<integer> {
    let mutable s = iter.state
    let value = s[0]
    if s[1] != 0 then { return Option.none }
    let done = value > iter.end or (value == iter.end and not iter.inclusive_end)
    if done then {
        s[1] = 1
        return Option.none
    }
    s[0] = value + 1
    if value + 1 > iter.end or (value + 1 == iter.end and not iter.inclusive_end) then {
        s[1] = 1
    }
    return Option.some(value: value)
}

function rangex_range_iter_remainder(iter: RangeIter) -> integer {
    let s = iter.state
    if s[1] != 0 then { return 0 }
    let value = s[0]
    if iter.inclusive_end then {
        if value > iter.end then { return 0 }
        return iter.end - value + 1
    }
    if value >= iter.end then { return 0 }
    return iter.end - value
}

function rangex_range_inclusive_iter_next(iter: RangeInclusiveIter) -> Option<integer> {
    let mutable s = iter.state
    let value = s[0]
    if s[1] != 0 then { return Option.none }
    if value > iter.end then {
        s[1] = 1
        return Option.none
    }
    s[0] = value + 1
    if value == iter.end then { s[1] = 1 }
    return Option.some(value: value)
}

function rangex_range_inclusive_iter_remainder(iter: RangeInclusiveIter) -> integer {
    let s = iter.state
    if s[1] != 0 then { return 0 }
    if s[0] > iter.end then { return 0 }
    return iter.end - s[0] + 1
}

function rangex_range_from_iter_next(iter: RangeFromIter) -> Option<integer> {
    let mutable s = iter.state
    let value = s[0]
    s[0] = value + 1
    return Option.some(value: value)
}

function rangex_range_from_iter_remainder(iter: RangeFromIter) -> integer {
    // RangeFrom is unbounded, so there is no finite remaining count; report -1.
    let ignored = iter.state[0]
    return -1
}

function rangex_range_is_subset(a: Range, b: Range) -> boolean {
    return a.start >= b.start and a.end <= b.end
}

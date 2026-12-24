// X standard library: circular linked lists (module ring)
//
// Implements the public API of Go's container/ring package.  A Ring is a node
// in a circular doubly-linked list; Next and Prev walk the ring and Link,
// Unlink, Move and Do operate on whole rings.

module ring

import errors

record Ring<T> {
    value: T,
    next: Option<Ring<T>>,
    prev: Option<Ring<T>>,
    length: integer,
    has_value: boolean,
}

function ring_new<T>(count: integer) -> Ring<T> {
    if count <= 0 then {
        return Ring(value: none, next: Option.none, prev: Option.none, length: 0, has_value: false)
    }
    let mutable first = Ring(value: none, next: Option.none, prev: Option.none, length: count, has_value: false)
    let mutable current = first
    let mutable i = 1
    while i < count {
        let node = Ring(value: none, next: Option.some(value: first), prev: Option.some(value: current), length: count, has_value: false)
        current.next = Option.some(value: node)
        current = node
        i += 1
    }
    first.prev = Option.some(value: current)
    first.length = count
    return first
}

function ring_is_empty<T>(r: Ring<T>) -> boolean {
    return r.length == 0
}

function ring_len<T>(r: Ring<T>) -> integer {
    return r.length
}

function ring_next<T>(r: Ring<T>) -> Ring<T> {
    when r.next is {
        Option.some(value: n) => { return n }
        Option.none => { return r }
    }
}

function ring_prev<T>(r: Ring<T>) -> Ring<T> {
    when r.prev is {
        Option.some(value: p) => { return p }
        Option.none => { return r }
    }
}

function ring_set_value<T>(mutable r: Ring<T>, value: T) {
    r.value = value
    r.has_value = true
}

function ring_get_value<T>(r: Ring<T>) -> Option<T> {
    if r.has_value then {
        return Option.some(value: r.value)
    }
    return Option.none
}

// Moves n % len(r) steps forward (negative moves backward) and returns the
// resulting ring node.  A zero ring is returned unchanged.
function ring_move<T>(r: Ring<T>, n: integer) -> Ring<T> {
    if r.length == 0 then {
        return r
    }
    let mutable steps = n % r.length
    let mutable current = r
    while steps > 0 {
        current = ring_next(current)
        steps -= 1
    }
    while steps < 0 {
        current = ring_prev(current)
        steps += 1
    }
    return current
}

// Links r with s so that s comes after r and returns the element that was
// formerly at r.Next().  Both rings must be non-empty.
function ring_link<T>(mutable r: Ring<T>, mutable s: Ring<T>) -> Ring<T> {
    if r.length == 0 or s.length == 0 then {
        _runtime_fail("ring.link: rings must not be empty")
    }
    let mutable r_next = ring_next(r)
    let mutable s_prev = ring_prev(s)
    let mutable total = r.length + s.length
    r.next = Option.some(value: s)
    s.prev = Option.some(value: r)
    r_next.prev = Option.some(value: s_prev)
    s_prev.next = Option.some(value: r_next)
    // update cached lengths for both rings
    let mutable node = r
    let mutable i = 0
    while i < total {
        node.length = total
        node = ring_next(node)
        i += 1
    }
    return r_next
}

// Removes n % r.Len() elements from ring r, starting at r.Next().  If
// n % r.Len() == 0, r remains unchanged and none is returned.  Otherwise the
// removed subring is returned and r keeps the remaining elements.
function ring_unlink<T>(mutable r: Ring<T>, n: integer) -> Option<Ring<T>> {
    if n <= 0 or r.length == 0 then {
        return Option.none
    }
    let remove_count = n % r.length
    if remove_count == 0 then {
        return Option.none
    }
    let mutable first_removed = ring_next(r)
    let mutable last_removed = r
    let mutable i = 0
    while i < remove_count {
        last_removed = ring_next(last_removed)
        i += 1
    }
    let mutable after = ring_next(last_removed)
    let remaining = r.length - remove_count
    r.next = Option.some(value: after)
    after.prev = Option.some(value: r)
    last_removed.next = Option.some(value: first_removed)
    first_removed.prev = Option.some(value: last_removed)
    let mutable node = r
    i = 0
    while i < remaining {
        node.length = remaining
        node = ring_next(node)
        i += 1
    }
    node = first_removed
    i = 0
    while i < remove_count {
        node.length = remove_count
        node = ring_next(node)
        i += 1
    }
    return Option.some(value: first_removed)
}

function ring_do<T>(r: Ring<T>, action: function(T) -> unit) {
    if r.length == 0 then {
        return
    }
    let mutable current = r
    let mutable i = 0
    while i < r.length {
        action(current.value)
        current = ring_next(current)
        i += 1
    }
}

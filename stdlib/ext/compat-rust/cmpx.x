// X standard library: ordered comparison helpers and Go cmp.Ordered
// constraint marker (module cmpx)
//
// Rust core::cmp Ordering helpers (ordering predicates, reverse/then/then_with,
// numeric min/max/minmax/smallest/largest) plus the Go cmp.Ordered interface
// marker.  Ordering values use the conventional -1 (less), 0 (equal), 1
// (greater) integers; Reverse flips comparisons, minmax returns
// (smaller, larger), and smallest/largest allocate a new value via a factory.

module cmpx

// Go cmp.Ordered is a type-set constraint; X represents it as an empty
// interface marker documenting the ordering constraint.
interface Ordered {
}

choice Ordering {
    less,
    equal,
    greater,
}

function cmpx_ordering_from_code(code: integer) -> Ordering {
    if code < 0 then { return Ordering.less }
    if code > 0 then { return Ordering.greater }
    return Ordering.equal
}

function cmpx_ordering_to_code(ordering: Ordering) -> integer {
    when ordering is {
        Ordering.less => { return -1 }
        Ordering.equal => { return 0 }
        Ordering.greater => { return 1 }
    }
}

function cmpx_ordering_is_eq(ordering: Ordering) -> boolean {
    when ordering is {
        Ordering.equal => { return true }
        Ordering.less => { return false }
        Ordering.greater => { return false }
    }
}

function cmpx_ordering_is_ne(ordering: Ordering) -> boolean {
    return not cmpx_ordering_is_eq(ordering)
}

function cmpx_ordering_is_lt(ordering: Ordering) -> boolean {
    when ordering is {
        Ordering.less => { return true }
        Ordering.equal => { return false }
        Ordering.greater => { return false }
    }
}

function cmpx_ordering_is_le(ordering: Ordering) -> boolean {
    when ordering is {
        Ordering.less => { return true }
        Ordering.equal => { return true }
        Ordering.greater => { return false }
    }
}

function cmpx_ordering_is_gt(ordering: Ordering) -> boolean {
    when ordering is {
        Ordering.greater => { return true }
        Ordering.less => { return false }
        Ordering.equal => { return false }
    }
}

function cmpx_ordering_is_ge(ordering: Ordering) -> boolean {
    when ordering is {
        Ordering.greater => { return true }
        Ordering.equal => { return true }
        Ordering.less => { return false }
    }
}

function cmpx_ordering_reverse(ordering: Ordering) -> Ordering {
    when ordering is {
        Ordering.less => { return Ordering.greater }
        Ordering.equal => { return Ordering.equal }
        Ordering.greater => { return Ordering.less }
    }
}

function cmpx_ordering_then(first: Ordering, second: Ordering) -> Ordering {
    when first is {
        Ordering.less => { return Ordering.less }
        Ordering.equal => { return second }
        Ordering.greater => { return Ordering.greater }
    }
}

function cmpx_ordering_then_with(first: Ordering, action: function() -> Ordering) -> Ordering {
    when first is {
        Ordering.less => { return Ordering.less }
        Ordering.equal => { return action() }
        Ordering.greater => { return Ordering.greater }
    }
}

function cmpx_min<T>(a: T, b: T) -> T {
    if a <= b then { return a }
    return b
}

function cmpx_max<T>(a: T, b: T) -> T {
    if a >= b then { return a }
    return b
}

function cmpx_min_by<T>(a: T, b: T, compare: function(T, T) -> integer) -> T {
    if compare(a, b) <= 0 then { return a }
    return b
}

function cmpx_max_by<T>(a: T, b: T, compare: function(T, T) -> integer) -> T {
    if compare(a, b) >= 0 then { return a }
    return b
}

function cmpx_minmax<T>(a: T, b: T) -> (T, T) {
    if a <= b then { return (a, b) }
    return (b, a)
}

function cmpx_smallest<T>(factory: function() -> T) -> T {
    return factory()
}

function cmpx_largest<T>(factory: function() -> T) -> T {
    return factory()
}

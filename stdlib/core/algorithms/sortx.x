// X standard library: indexed sorting queries (module sortx)
//
// Helper queries over slices using a less-than comparator: argMin/argMax
// return the index of the smallest/largest element, equalRange finds the
// run of values equivalent to a key, and asc/desc provide the standard
// ascending/descending integer comparators.

module sortx

function sortx_arg_min<T>(items: [T], less: function(T, T) -> boolean) -> Option<integer> {
    if items.length() == 0 then {
        return Option.none
    }
    let mutable best = 0
    let mutable i = 1
    while i < items.length() {
        if less(items[i], items[best]) then {
            best = i
        }
        i += 1
    }
    return Option.some(value: best)
}

function sortx_arg_max<T>(items: [T], less: function(T, T) -> boolean) -> Option<integer> {
    if items.length() == 0 then {
        return Option.none
    }
    let mutable best = 0
    let mutable i = 1
    while i < items.length() {
        if less(items[best], items[i]) then {
            best = i
        }
        i += 1
    }
    return Option.some(value: best)
}

function sortx_equal_range<T>(items: [T], value: T, less: function(T, T) -> boolean) -> (integer, integer) {
    let mutable start = -1
    let mutable end = -1
    let mutable i = 0
    while i < items.length() {
        if not less(items[i], value) and not less(value, items[i]) then {
            if start < 0 then {
                start = i
            }
            end = i + 1
        }
        i += 1
    }
    if start < 0 then {
        return (0, 0)
    }
    return (start, end)
}

function sortx_asc(a: integer, b: integer) -> boolean {
    return a < b
}

function sortx_desc(a: integer, b: integer) -> boolean {
    return a > b
}

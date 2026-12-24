// X standard library: sorting and searching (module sort)
//
// Stable insertion sort for the scalar element types available in the current
// prototype.  Non-NaN floats sort by the usual numeric order; NaN values are
// placed after all non-NaN values and preserve their relative order.

module sort

import errors

function sort_float_less(a: float, b: float) -> boolean {
    let a_nan = a != a
    let b_nan = b != b
    if a_nan then {
        return false
    }
    if b_nan then {
        return true
    }
    return a < b
}

function sort_integers(mutable items: [integer]) {
    let count = items.length()
    let mutable i = 1
    while i < count {
        let value = items[i]
        let mutable j = i
        while j > 0 and value < items[j - 1] {
            items[j] = items[j - 1]
            j -= 1
        }
        items[j] = value
        i += 1
    }
}

function sort_strings(mutable items: [string]) {
    let count = items.length()
    let mutable i = 1
    while i < count {
        let value = items[i]
        let mutable j = i
        while j > 0 and value < items[j - 1] {
            items[j] = items[j - 1]
            j -= 1
        }
        items[j] = value
        i += 1
    }
}

function sort_floats(mutable items: [float]) {
    let count = items.length()
    let mutable i = 1
    while i < count {
        let value = items[i]
        let mutable j = i
        while j > 0 and sort_float_less(value, items[j - 1]) {
            items[j] = items[j - 1]
            j -= 1
        }
        items[j] = value
        i += 1
    }
}

function sort_binary_search_integers(items: [integer], value: integer) -> Option<integer> {
    let mutable low = 0
    let mutable high = items.length()
    while low < high {
        let middle = low + (high - low) / 2
        if items[middle] < value then {
            low = middle + 1
        } else {
            high = middle
        }
    }
    if low < items.length() and items[low] == value then {
        return Option.some(value: low)
    }
    return Option.none
}

function sort_binary_search_strings(items: [string], value: string) -> Option<integer> {
    let mutable low = 0
    let mutable high = items.length()
    while low < high {
        let middle = low + (high - low) / 2
        if items[middle] < value then {
            low = middle + 1
        } else {
            high = middle
        }
    }
    if low < items.length() and items[low] == value then {
        return Option.some(value: low)
    }
    return Option.none
}

// Stable insertion sort driven by a caller-supplied strict less-than predicate.
function sort_by<T>(mutable items: [T], less: function(T, T) -> boolean) {
    let count = items.length()
    let mutable i = 1
    while i < count {
        let value = items[i]
        let mutable j = i
        while j > 0 and less(value, items[j - 1]) {
            items[j] = items[j - 1]
            j -= 1
        }
        items[j] = value
        i += 1
    }
}

// Alias documenting that sort.by is stable (insertion sort).
function sort_stable_by<T>(mutable items: [T], less: function(T, T) -> boolean) {
    sort_by(items, less)
}

function sort_is_sorted_integers(items: [integer]) -> boolean {
    let mutable i = 1
    while i < items.length() {
        if items[i] < items[i - 1] then {
            return false
        }
        i += 1
    }
    return true
}

function sort_is_sorted_strings(items: [string]) -> boolean {
    let mutable i = 1
    while i < items.length() {
        if items[i] < items[i - 1] then {
            return false
        }
        i += 1
    }
    return true
}

function sort_is_sorted_floats(items: [float]) -> boolean {
    let mutable i = 1
    while i < items.length() {
        if sort_float_less(items[i], items[i - 1]) then {
            return false
        }
        i += 1
    }
    return true
}

function sort_is_sorted_by<T>(items: [T], less: function(T, T) -> boolean) -> boolean {
    let mutable i = 1
    while i < items.length() {
        if less(items[i], items[i - 1]) then {
            return false
        }
        i += 1
    }
    return true
}

function sort_binary_search_floats(items: [float], value: float) -> Option<integer> {
    let mutable low = 0
    let mutable high = items.length()
    while low < high {
        let middle = low + (high - low) / 2
        if sort_float_less(items[middle], value) then {
            low = middle + 1
        } else {
            high = middle
        }
    }
    if low < items.length() and items[low] == value then {
        return Option.some(value: low)
    }
    return Option.none
}

// Binary search in a sorted list using compare(element) returning negative,
// zero, or positive relative to the target value.
function sort_binary_search_by<T>(items: [T], compare: function(T) -> integer) -> Option<integer> {
    let mutable low = 0
    let mutable high = items.length()
    while low < high {
        let middle = low + (high - low) / 2
        let ordering = compare(items[middle])
        if ordering < 0 then {
            low = middle + 1
        } else if ordering > 0 then {
            high = middle
        } else {
            return Option.some(value: middle)
        }
    }
    return Option.none
}

// X standard library: sorting and searching (module sort)
//
// Stable bottom-up merge sort for the element types exposed by this module
// (integer, string, float) and for caller-supplied strict less-than
// comparators.  Short runs are finished with insertion sort and then merged
// iteratively in a reusable auxiliary buffer, giving O(n log n) comparisons
// and O(n) extra space while preserving the relative order of equal elements.
// Non-NaN floats sort by the usual numeric order; NaN values are placed after
// all non-NaN values and preserve their relative order (sort_float_less never
// treats NaN as less than anything).  Binary search helpers require input
// already sorted by the same ordering.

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

// Sort one short run with insertion sort using the given comparator.
function sort_insertion_run<T>(mutable items: [T], start: integer, end: integer, less: function(T, T) -> boolean) {
    let mutable i = start + 1
    while i < end {
        let value = items[i]
        let mutable j = i
        while j > start and less(value, items[j - 1]) {
            items[j] = items[j - 1]
            j -= 1
        }
        items[j] = value
        i += 1
    }
}

// Merge adjacent runs of length `width` from source into target.  Taking the
// left run on ties keeps the merge stable.
function sort_merge_pass<T>(mutable target: [T], source: [T], count: integer, width: integer, less: function(T, T) -> boolean) {
    let mutable start = 0
    while start < count {
        let middle = start + width
        if middle >= count then {
            let mutable k = start
            while k < count {
                target[k] = source[k]
                k += 1
            }
        } else {
            let mutable end = start + 2 * width
            if end > count then {
                end = count
            }
            let mutable left = start
            let mutable right = middle
            let mutable out = start
            while left < middle and right < end {
                if less(source[right], source[left]) then {
                    target[out] = source[right]
                    right += 1
                } else {
                    target[out] = source[left]
                    left += 1
                }
                out += 1
            }
            while left < middle {
                target[out] = source[left]
                left += 1
                out += 1
            }
            while right < end {
                target[out] = source[right]
                right += 1
                out += 1
            }
        }
        start += 2 * width
    }
}

// Stable bottom-up merge sort driven by a caller-supplied strict less-than
// predicate.  Runs of up to 32 elements use insertion sort; longer runs are
// merged in place using one auxiliary buffer.  Ties keep the left run first,
// so equal elements retain their input order.
function sort_by<T>(mutable items: [T], less: function(T, T) -> boolean) {
    let count = items.length()
    let cutoff = 32
    if count <= cutoff then {
        sort_insertion_run(items, 0, count, less)
        return
    }
    let mutable buffer: [T] = []
    let mutable index = 0
    while index < count {
        buffer.push(items[index])
        index += 1
    }
    let mutable start = 0
    while start < count {
        let mutable end = start + cutoff
        if end > count then {
            end = count
        }
        sort_insertion_run(items, start, end, less)
        start += cutoff
    }
    let mutable source: [T] = items
    let mutable target: [T] = buffer
    let mutable result_in_items = true
    let mutable width = cutoff
    while width < count {
        sort_merge_pass(target, source, count, width, less)
        let temporary: [T] = source
        source = target
        target = temporary
        result_in_items = not result_in_items
        width = width * 2
    }
    if not result_in_items then {
        let mutable k = 0
        while k < count {
            items[k] = source[k]
            k += 1
        }
    }
}

// Alias documenting that sort.by is stable (bottom-up merge sort).
function sort_stable_by<T>(mutable items: [T], less: function(T, T) -> boolean) {
    sort_by(items, less)
}

function sort_integers(mutable items: [integer]) {
    sort_by(items, function (a: integer, b: integer) -> boolean { return a < b })
}

function sort_strings(mutable items: [string]) {
    sort_by(items, function (a: string, b: string) -> boolean { return a < b })
}

function sort_floats(mutable items: [float]) {
    sort_by(items, sort_float_less)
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

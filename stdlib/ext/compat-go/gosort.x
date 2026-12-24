// X standard library compatibility layer: Go sort (module gosort)
//
// Real sorting and searching implementations:
//   * IntSlice / Float64Slice / StringSlice wrappers with Len/Less/Swap/
//     Search/Sort and the package-level Ints/Float64s/Strings helpers.
//   * Interface { Len, Less, Swap } as three closures, with an in-place
//     heapsort (Sort), stable adjacent insertion sort (Stable), IsSorted and
//     Reverse adapters.
//   * Slice / SliceStable / SliceIsSorted over X slices with index callbacks.
//   * Search / Find binary searches (exact Go semantics) and SearchInts /
//     SearchFloat64s / SearchStrings convenience forms.

module gosort

import sort

record GoSortIntSlice {
    items: [integer],
}

record GoSortFloat64Slice {
    items: [float],
}

record GoSortStringSlice {
    items: [string],
}

record GoSortInterface {
    length_fn: function() -> integer,
    less_fn: function(integer, integer) -> boolean,
    swap_fn: function(integer, integer) -> unit,
}

// ---- slice wrappers ----

function gosort_int_slice_new(items: [integer]) -> GoSortIntSlice {
    return GoSortIntSlice(items: items)
}

function gosort_int_slice_len(data: GoSortIntSlice) -> integer {
    return data.items.length()
}

function gosort_int_slice_less(data: GoSortIntSlice, i: integer, j: integer) -> boolean {
    return data.items[i] < data.items[j]
}

function gosort_int_slice_swap(mutable data: GoSortIntSlice, i: integer, j: integer) {
    let saved = data.items[i]
    data.items[i] = data.items[j]
    data.items[j] = saved
}

function gosort_int_slice_search(data: GoSortIntSlice, value: integer) -> integer {
    return gosort_search_ints(data.items, value)
}

function gosort_int_slice_sort(mutable data: GoSortIntSlice) {
    sort.integers(data.items)
}

function gosort_float64_slice_new(items: [float]) -> GoSortFloat64Slice {
    return GoSortFloat64Slice(items: items)
}

function gosort_float64_slice_len(data: GoSortFloat64Slice) -> integer {
    return data.items.length()
}

function gosort_float64_slice_less(data: GoSortFloat64Slice, i: integer, j: integer) -> boolean {
    return sort.float_less(data.items[i], data.items[j])
}

function gosort_float64_slice_swap(mutable data: GoSortFloat64Slice, i: integer, j: integer) {
    let saved = data.items[i]
    data.items[i] = data.items[j]
    data.items[j] = saved
}

function gosort_float64_slice_search(data: GoSortFloat64Slice, value: float) -> integer {
    return gosort_search_float64s(data.items, value)
}

function gosort_float64_slice_sort(mutable data: GoSortFloat64Slice) {
    sort.floats(data.items)
}

function gosort_string_slice_new(items: [string]) -> GoSortStringSlice {
    return GoSortStringSlice(items: items)
}

function gosort_string_slice_len(data: GoSortStringSlice) -> integer {
    return data.items.length()
}

function gosort_string_slice_less(data: GoSortStringSlice, i: integer, j: integer) -> boolean {
    return data.items[i] < data.items[j]
}

function gosort_string_slice_swap(mutable data: GoSortStringSlice, i: integer, j: integer) {
    let saved = data.items[i]
    data.items[i] = data.items[j]
    data.items[j] = saved
}

function gosort_string_slice_search(data: GoSortStringSlice, value: string) -> integer {
    return gosort_search_strings(data.items, value)
}

function gosort_string_slice_sort(mutable data: GoSortStringSlice) {
    sort.strings(data.items)
}

// ---- Interface adapters ----

function gosort_interface_from_int_slice(data: GoSortIntSlice) -> GoSortInterface {
    let get_len = function () -> integer { return gosort_int_slice_len(data) }
    let get_less = function (i: integer, j: integer) -> boolean { return gosort_int_slice_less(data, i, j) }
    let get_swap = function (i: integer, j: integer) -> unit { gosort_int_slice_swap(data, i, j) }
    return GoSortInterface(length_fn: get_len, less_fn: get_less, swap_fn: get_swap)
}

function gosort_interface_from_float64_slice(data: GoSortFloat64Slice) -> GoSortInterface {
    let get_len = function () -> integer { return gosort_float64_slice_len(data) }
    let get_less = function (i: integer, j: integer) -> boolean { return gosort_float64_slice_less(data, i, j) }
    let get_swap = function (i: integer, j: integer) -> unit { gosort_float64_slice_swap(data, i, j) }
    return GoSortInterface(length_fn: get_len, less_fn: get_less, swap_fn: get_swap)
}

function gosort_interface_from_string_slice(data: GoSortStringSlice) -> GoSortInterface {
    let get_len = function () -> integer { return gosort_string_slice_len(data) }
    let get_less = function (i: integer, j: integer) -> boolean { return gosort_string_slice_less(data, i, j) }
    let get_swap = function (i: integer, j: integer) -> unit { gosort_string_slice_swap(data, i, j) }
    return GoSortInterface(length_fn: get_len, less_fn: get_less, swap_fn: get_swap)
}

function gosort_interface_len(data: GoSortInterface) -> integer {
    let f = data.length_fn
    return f()
}

function gosort_interface_less(data: GoSortInterface, i: integer, j: integer) -> boolean {
    let f = data.less_fn
    return f(i, j)
}

function gosort_interface_swap(data: GoSortInterface, i: integer, j: integer) {
    let f = data.swap_fn
    f(i, j)
}

// ---- Interface algorithms ----

function gosort_sift_down(data: GoSortInterface, low: integer, high: integer, root: integer) {
    let mutable r = root
    let mutable done = false
    while not done {
        let child = 2 * r + 1
        if child >= high then {
            done = true
        } else {
            let mutable c = child
            if c + 1 < high and gosort_interface_less(data, c, c + 1) then {
                c += 1
            }
            if gosort_interface_less(data, r, c) then {
                gosort_interface_swap(data, r, c)
                r = c
            } else {
                done = true
            }
        }
    }
}

function gosort_sort(data: GoSortInterface) {
    let count = gosort_interface_len(data)
    let mutable i = count / 2
    while i > 0 {
        i -= 1
        gosort_sift_down(data, i, count, i)
    }
    let mutable end = count
    while end > 1 {
        end -= 1
        gosort_interface_swap(data, 0, end)
        gosort_sift_down(data, 0, end, 0)
    }
}

function gosort_stable(data: GoSortInterface) {
    let count = gosort_interface_len(data)
    let mutable i = 1
    while i < count {
        let mutable j = i
        while j > 0 and gosort_interface_less(data, j, j - 1) {
            gosort_interface_swap(data, j, j - 1)
            j -= 1
        }
        i += 1
    }
}

function gosort_is_sorted(data: GoSortInterface) -> boolean {
    let count = gosort_interface_len(data)
    let mutable i = 1
    while i < count {
        if gosort_interface_less(data, i, i - 1) then {
            return false
        }
        i += 1
    }
    return true
}

function gosort_reverse(data: GoSortInterface) -> GoSortInterface {
    let get_len = function () -> integer { return gosort_interface_len(data) }
    let get_less = function (i: integer, j: integer) -> boolean {
        return gosort_interface_less(data, j, i)
    }
    let get_swap = function (i: integer, j: integer) -> unit {
        gosort_interface_swap(data, i, j)
    }
    return GoSortInterface(length_fn: get_len, less_fn: get_less, swap_fn: get_swap)
}

// ---- Slice / SliceStable / SliceIsSorted ----

function gosort_slice<T>(mutable items: [T], less: function(integer, integer) -> boolean) {
    let count = items.length()
    let mutable start = count / 2
    while start > 0 {
        start -= 1
        let mutable root = start
        let mutable done = false
        while not done {
            let child = 2 * root + 1
            if child >= count then {
                done = true
            } else {
                let mutable c = child
                if c + 1 < count and less(c, c + 1) then {
                    c += 1
                }
                if less(root, c) then {
                    let saved = items[root]
                    items[root] = items[c]
                    items[c] = saved
                    root = c
                } else {
                    done = true
                }
            }
        }
    }
    let mutable end = count
    while end > 1 {
        end -= 1
        let saved = items[0]
        items[0] = items[end]
        items[end] = saved
        let mutable root = 0
        let mutable done = false
        while not done {
            let child = 2 * root + 1
            if child >= end then {
                done = true
            } else {
                let mutable c = child
                if c + 1 < end and less(c, c + 1) then {
                    c += 1
                }
                if less(root, c) then {
                    let tmp = items[root]
                    items[root] = items[c]
                    items[c] = tmp
                    root = c
                } else {
                    done = true
                }
            }
        }
    }
}

function gosort_slice_stable<T>(mutable items: [T], less: function(integer, integer) -> boolean) {
    let count = items.length()
    let mutable i = 1
    while i < count {
        let mutable j = i
        while j > 0 and less(j, j - 1) {
            let saved = items[j]
            items[j] = items[j - 1]
            items[j - 1] = saved
            j -= 1
        }
        i += 1
    }
}

function gosort_slice_is_sorted<T>(items: [T], less: function(integer, integer) -> boolean) -> boolean {
    let count = items.length()
    let mutable i = 1
    while i < count {
        if less(i, i - 1) then {
            return false
        }
        i += 1
    }
    return true
}

// ---- scalar helpers ----

function gosort_ints(mutable items: [integer]) {
    sort.integers(items)
}

function gosort_ints_are_sorted(items: [integer]) -> boolean {
    return sort.is_sorted_integers(items)
}

function gosort_strings(mutable items: [string]) {
    sort.strings(items)
}

function gosort_strings_are_sorted(items: [string]) -> boolean {
    return sort.is_sorted_strings(items)
}

function gosort_float64s(mutable items: [float]) {
    sort.floats(items)
}

function gosort_float64s_are_sorted(items: [float]) -> boolean {
    return sort.is_sorted_floats(items)
}

function gosort_search(n: integer, f: function(integer) -> boolean) -> integer {
    let mutable low = 0
    let mutable high = n
    while low < high {
        let middle = low + (high - low) / 2
        if f(middle) then {
            high = middle
        } else {
            low = middle + 1
        }
    }
    return low
}

function gosort_find(n: integer, cmp: function(integer) -> integer) -> (integer, boolean) {
    let mutable low = 0
    let mutable high = n
    while low < high {
        let middle = low + (high - low) / 2
        if cmp(middle) > 0 then {
            low = middle + 1
        } else {
            high = middle
        }
    }
    let found = low < n and cmp(low) == 0
    return (low, found)
}

function gosort_search_ints(items: [integer], value: integer) -> integer {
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
    return low
}

function gosort_search_float64s(items: [float], value: float) -> integer {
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
    return low
}

function gosort_search_strings(items: [string], value: string) -> integer {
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
    return low
}

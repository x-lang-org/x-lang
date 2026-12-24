// X standard library: lane-wise SIMD helper operations (module simdx)
//
// X represents vectors as ordinary lists, so these helpers provide the
// lane-manipulation operations from std.simd: iota, repeat, extract, join,
// interlace/deinterlace, masks and prefix scans.  They work on any lane
// count and are independent of a particular CPU vector width.

module simdx

import lists

function simdx_len<T>(items: [T]) -> integer {
    return items.length()
}

function simdx_iota(count: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < count {
        out.push(i)
        i += 1
    }
    return out
}

function simdx_repeat<T>(value: T, count: integer) -> [T] {
    let mutable out: [T] = []
    let mutable i = 0
    while i < count {
        out.push(value)
        i += 1
    }
    return out
}

function simdx_extract<T>(items: [T], index: integer) -> Option<T> {
    if index < 0 or index >= items.length() then {
        return Option.none
    }
    return Option.some(value: items[index])
}

function simdx_join<T>(first: [T], second: [T]) -> [T] {
    let mutable out: [T] = []
    let mutable i = 0
    while i < first.length() {
        out.push(first[i])
        i += 1
    }
    i = 0
    while i < second.length() {
        out.push(second[i])
        i += 1
    }
    return out
}

function simdx_interlace<T>(first: [T], second: [T]) -> [T] {
    let count = simdx_min_int(first.length(), second.length())
    let mutable out: [T] = []
    let mutable i = 0
    while i < count {
        out.push(first[i])
        out.push(second[i])
        i += 1
    }
    return out
}

function simdx_deinterlace<T>(items: [T]) -> ([T], [T]) {
    let mutable even: [T] = []
    let mutable odd: [T] = []
    let mutable i = 0
    while i < items.length() {
        if i % 2 == 0 then {
            even.push(items[i])
        } else {
            odd.push(items[i])
        }
        i += 1
    }
    return (even, odd)
}

function simdx_count_trues(mask: [boolean]) -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < mask.length() {
        if mask[i] then {
            count += 1
        }
        i += 1
    }
    return count
}

function simdx_first_true(mask: [boolean]) -> Option<integer> {
    let mutable i = 0
    while i < mask.length() {
        if mask[i] then {
            return Option.some(value: i)
        }
        i += 1
    }
    return Option.none
}

function simdx_last_true(mask: [boolean]) -> Option<integer> {
    let mutable i = mask.length() - 1
    while i >= 0 {
        if mask[i] then {
            return Option.some(value: i)
        }
        i -= 1
    }
    return Option.none
}

function simdx_count_elements_with_value<T>(items: [T], value: T) -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            count += 1
        }
        i += 1
    }
    return count
}

function simdx_first_index_of_value<T>(items: [T], value: T) -> Option<integer> {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return Option.some(value: i)
        }
        i += 1
    }
    return Option.none
}

function simdx_last_index_of_value<T>(items: [T], value: T) -> Option<integer> {
    let mutable i = items.length() - 1
    while i >= 0 {
        if items[i] == value then {
            return Option.some(value: i)
        }
        i -= 1
    }
    return Option.none
}

function simdx_reverse_order<T>(items: [T]) -> [T] {
    let mutable out: [T] = []
    let mutable i = items.length() - 1
    while i >= 0 {
        out.push(items[i])
        i -= 1
    }
    return out
}

function simdx_rotate_elements_left<T>(items: [T], amount: integer) -> [T] {
    let count = items.length()
    let mutable out: [T] = []
    if count == 0 then {
        return out
    }
    let mutable shift = amount % count
    if shift < 0 then {
        shift += count
    }
    let mutable i = 0
    while i < count {
        out.push(items[(i + shift) % count])
        i += 1
    }
    return out
}

function simdx_rotate_elements_right<T>(items: [T], amount: integer) -> [T] {
    let count = items.length()
    let mutable out: [T] = []
    if count == 0 then {
        return out
    }
    let mutable shift = amount % count
    if shift < 0 then {
        shift += count
    }
    return simdx_rotate_elements_left(items, count - shift)
}

function simdx_shift_elements_left(items: [integer], amount: integer) -> [integer] {
    let count = items.length()
    let mutable out: [integer] = []
    if amount >= count then {
        return simdx_zeros(count)
    }
    let mutable shift = amount
    if shift < 0 then {
        shift = 0
    }
    let mutable i = 0
    while i < count {
        if i + shift < count then {
            out.push(items[i + shift])
        } else {
            out.push(0)
        }
        i += 1
    }
    return out
}

function simdx_shift_elements_right(items: [integer], amount: integer) -> [integer] {
    let count = items.length()
    let mutable out: [integer] = []
    let mutable shift = amount
    if shift < 0 then {
        shift = 0
    }
    let mutable i = 0
    while i < count {
        if i < shift then {
            out.push(0)
        } else {
            out.push(items[i - shift])
        }
        i += 1
    }
    return out
}

function simdx_prefix_scan(items: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable running = 0
    let mutable i = 0
    while i < items.length() {
        running += items[i]
        out.push(running)
        i += 1
    }
    return out
}

function simdx_prefix_scan_with_func(items: [integer], combine: function(integer, integer) -> integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < items.length() {
        if i == 0 then {
            out.push(items[0])
        } else {
            out.push(combine(out[i - 1], items[i]))
        }
        i += 1
    }
    return out
}

function simdx_merge_shift(first: [integer], second: [integer], shift: integer) -> [integer] {
    let count = first.length()
    let mutable out: [integer] = []
    let mutable i = 0
    while i < count {
        if i + shift >= 0 and i + shift < second.length() then {
            out.push(second[i + shift])
        } else {
            out.push(first[i])
        }
        i += 1
    }
    return out
}

function simdx_suggest_vector_length(bit_size: integer, suggested: integer) -> integer {
    let mutable width = suggested
    if width <= 0 then {
        width = 1
    }
    if width > bit_size then {
        width = bit_size
    }
    return width
}

function simdx_suggest_vector_length_for_cpu(bit_size: integer, suggested: integer) -> integer {
    return simdx_suggest_vector_length(bit_size, suggested)
}

function simdx_min_int(a: integer, b: integer) -> integer {
    if a < b then { return a }
    return b
}

function simdx_zeros(count: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < count {
        out.push(0)
        i += 1
    }
    return out
}

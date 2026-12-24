// X standard library: extra memory/slice helpers (module memx)
//
// Alignment arithmetic, slice copying, diffing and repeat collapsing that
// complement the core mem equivalents (bytes/strings/lists).

module memx

function memx_align_backward(address: integer, alignment: integer) -> integer {
    if alignment <= 0 then {
        return address
    }
    return address - (address % alignment)
}

function memx_align_forward(address: integer, alignment: integer) -> integer {
    if alignment <= 0 then {
        return address
    }
    let remainder = address % alignment
    if remainder == 0 then {
        return address
    }
    return address + (alignment - remainder)
}

function memx_align_backward_any_align(address: integer, alignment: integer) -> integer {
    return memx_align_backward(address, alignment)
}

function memx_align_forward_any_align(address: integer, alignment: integer) -> integer {
    return memx_align_forward(address, alignment)
}

function memx_pow2(exponent: integer) -> integer {
    let mutable result = 1
    let mutable i = 0
    while i < exponent {
        result *= 2
        i += 1
    }
    return result
}

function memx_align_forward_log2(address: integer, log2_alignment: integer) -> integer {
    if log2_alignment <= 0 then {
        return address
    }
    return memx_align_forward(address, memx_pow2(log2_alignment))
}

function memx_align_backward_log2(address: integer, log2_alignment: integer) -> integer {
    if log2_alignment <= 0 then {
        return address
    }
    return memx_align_backward(address, memx_pow2(log2_alignment))
}

function memx_align_pointer(address: integer, alignment: integer) -> Option<integer> {
    if alignment <= 0 then {
        return Option.none
    }
    return Option.some(value: memx_align_forward(address, alignment))
}

function memx_copy_forwards<T>(mutable destination: [T], source: [T]) {
    let mutable count = source.length()
    if destination.length() < count then {
        count = destination.length()
    }
    let mutable i = 0
    while i < count {
        destination[i] = source[i]
        i += 1
    }
}

function memx_copy_backwards<T>(mutable destination: [T], source: [T]) {
    let mutable count = source.length()
    if destination.length() < count then {
        count = destination.length()
    }
    let mutable i = count - 1
    while i >= 0 {
        destination[i] = source[i]
        i -= 1
    }
}

function memx_find_diff<T>(first: [T], second: [T]) -> Option<integer> {
    let shorter = memx_min(first.length(), second.length())
    let mutable i = 0
    while i < shorter {
        if first[i] != second[i] then {
            return Option.some(value: i)
        }
        i += 1
    }
    if first.length() == second.length() then {
        return Option.none
    }
    return Option.some(value: shorter)
}

function memx_collapse_repeats<T>(items: [T], element: T) -> [T] {
    let mutable out: [T] = []
    let mutable i = 0
    while i < items.length() {
        if items[i] == element and out.length() > 0 and out[out.length() - 1] == element then {
            // skip a repeated run of the collapsed element
        } else {
            out.push(items[i])
        }
        i += 1
    }
    return out
}

function memx_contains_at_least_integers(haystack: [integer], expected_count: integer, needle: [integer]) -> boolean {
    if expected_count <= 0 then {
        return true
    }
    if needle.length() == 0 then {
        return true
    }
    let mutable found = 0
    let mutable i = 0
    while i + needle.length() <= haystack.length() {
        let mutable matched = true
        let mutable j = 0
        while j < needle.length() {
            if haystack[i + j] != needle[j] then {
                matched = false
            }
            j += 1
        }
        if matched then {
            found += 1
            if found >= expected_count then {
                return true
            }
            i += needle.length()
        } else {
            i += 1
        }
    }
    return false
}

function memx_concat_with_sentinel<T>(slices: [[T]], sentinel: T) -> [T] {
    let mutable out: [T] = []
    let mutable i = 0
    while i < slices.length() {
        let part = slices[i]
        let mutable j = 0
        while j < part.length() {
            out.push(part[j])
            j += 1
        }
        i += 1
    }
    out.push(sentinel)
    return out
}

function memx_is_valid_align(alignment: integer) -> boolean {
    if alignment <= 0 then {
        return false
    }
    return (alignment & (alignment - 1)) == 0
}

function memx_is_aligned(address: integer, alignment: integer) -> boolean {
    if not memx_is_valid_align(alignment) then {
        return false
    }
    return address % alignment == 0
}

function memx_alignment_of(size: integer) -> integer {
    if size <= 1 then {
        return 1
    }
    let mutable value = 1
    while value < size {
        value *= 2
    }
    return value
}

function memx_min(a: integer, b: integer) -> integer {
    if a < b then { return a }
    return b
}

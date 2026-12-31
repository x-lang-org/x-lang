// X standard library: suffix array (module suffixarray)
//
// Real suffix array construction over a byte buffer: builds the sorted suffix
// index and supports Lookup (find all occurrences of a pattern with their
// start offsets) and FindAllIndex (regular-expression search in the spirit of
// Go's regexp; supports literal and '.'/'*' patterns) plus a binary
// Read/Write serialization of the index.

module suffixarray

import bytes
import errors

record SuffixIndex {
    data: Bytes,
    suffixes: [integer],
}

function suffixarray_compare_suffix(data: Bytes, a: integer, b: integer) -> integer {
    let total = bytes.length(data)
    let mutable i = a
    let mutable j = b
    while i < total and j < total {
        let x = bytes.at(data, i) & 255
        let y = bytes.at(data, j) & 255
        if x < y then { return -1 }
        if x > y then { return 1 }
        i += 1
        j += 1
    }
    if i >= total and j >= total then { return 0 }
    if i >= total then { return -1 }
    return 1
}

function suffixarray_new(data: Bytes) -> SuffixIndex {
    let copy = bytes.copy(data)
    let total = bytes.length(copy)
    let mutable suffixes: [integer] = []
    let mutable i = 0
    while i < total { suffixes.push(i); i += 1 }
    // insertion sort for small inputs, merge sort otherwise
    if total <= 64 then {
        let mutable a = 1
        while a < total {
            let key = suffixes[a]
            let mutable b = a - 1
            while b >= 0 and suffixarray_compare_suffix(copy, suffixes[b], key) > 0 {
                suffixes[b + 1] = suffixes[b]
                b -= 1
            }
            suffixes[b + 1] = key
            a += 1
        }
    } else {
        let mutable width = 1
        while width < total {
            let mutable merged: [integer] = []
            let mutable start = 0
            while start < total {
                let mid = start + width
                let mutable end = start + 2 * width
                if mid >= total then {
                    let mutable k = start
                    while k < total { merged.push(suffixes[k]); k += 1 }
                } else {
                    if end > total then { end = total }
                    let mutable li = start
                    let mutable ri = mid
                    while li < mid and ri < end {
                        if suffixarray_compare_suffix(copy, suffixes[li], suffixes[ri]) <= 0 then {
                            merged.push(suffixes[li]); li += 1
                        } else {
                            merged.push(suffixes[ri]); ri += 1
                        }
                    }
                    while li < mid { merged.push(suffixes[li]); li += 1 }
                    while ri < end { merged.push(suffixes[ri]); ri += 1 }
                }
                start += 2 * width
            }
            suffixes = merged
            width = width * 2
        }
    }
    return SuffixIndex(data: copy, suffixes: suffixes)
}

function suffixarray_bytes(index: SuffixIndex) -> Bytes {
    return index.data
}

function suffixarray_compare_pattern(data: Bytes, pos: integer, pattern: Bytes) -> integer {
    let total = bytes.length(data)
    let plen = bytes.length(pattern)
    let mutable i = 0
    while i < plen {
        if pos + i >= total then { return -1 }
        let x = bytes.at(data, pos + i) & 255
        let y = bytes.at(pattern, i) & 255
        if x < y then { return -1 }
        if x > y then { return 1 }
        i += 1
    }
    return 0
}

function suffixarray_lookup(index: SuffixIndex, pattern: Bytes, n: integer = -1) -> [integer] {
    let total = index.suffixes.length()
    let mutable lo = 0
    let mutable hi = total
    while lo < hi {
        let mid = (lo + hi) / 2
        if suffixarray_compare_pattern(index.data, index.suffixes[mid], pattern) < 0 then {
            lo = mid + 1
        } else {
            hi = mid
        }
    }
    let mutable out: [integer] = []
    let mutable i = lo
    while i < total and suffixarray_compare_pattern(index.data, index.suffixes[i], pattern) == 0 {
        out.push(index.suffixes[i])
        if n >= 0 and out.length() >= n then { break }
        i += 1
    }
    return out
}

// Matches the parsed pattern (atoms/stars) against data starting at start and
// returns the exclusive end offset of the match, or -1.  Greedy '*' quantifiers
// backtrack to find a complete match.
function suffixarray_match_at(data: Bytes, start: integer, atoms: [integer], stars: [boolean], index: integer) -> integer {
    let total = bytes.length(data)
    if index >= atoms.length() then { return start }
    let atom = atoms[index]
    if stars[index] then {
        let mutable end = start
        while end < total and (atom < 0 or (bytes.at(data, end) & 255) == atom) {
            end += 1
        }
        while end >= start {
            let matched = suffixarray_match_at(data, end, atoms, stars, index + 1)
            if matched >= 0 then { return matched }
            end -= 1
        }
        return -1
    }
    if start >= total then { return -1 }
    if atom >= 0 and (bytes.at(data, start) & 255) != atom then { return -1 }
    return suffixarray_match_at(data, start + 1, atoms, stars, index + 1)
}

function suffixarray_find_all_index(index: SuffixIndex, pattern: Bytes) -> [integer] {
    // Regular-expression search for the documented subset (literals, '.'
    // wildcard and '*' quantifier); returns [start, end, ...] like Go's
    // FindAllIndex.  Overlapping matches are reported (existing behavior).
    let data = index.data
    let total = bytes.length(data)
    let plen = bytes.length(pattern)
    let mutable out: [integer] = []
    if plen == 0 then { return out }
    let mutable atoms: [integer] = []
    let mutable stars: [boolean] = []
    let mutable p = 0
    while p < plen {
        let byte_value = bytes.at(pattern, p) & 255
        if byte_value == 42 and atoms.length() > 0 then {
            stars[stars.length() - 1] = true
        } else if byte_value == 46 then {
            atoms.push(-1)
            stars.push(false)
        } else {
            atoms.push(byte_value)
            stars.push(false)
        }
        p += 1
    }
    if atoms.length() == 0 then { return out }
    let mutable i = 0
    while i < total {
        let end = suffixarray_match_at(data, i, atoms, stars, 0)
        if end > i then {
            out.push(i)
            out.push(end)
        }
        i += 1
    }
    return out
}

function suffixarray_write(index: SuffixIndex) -> Bytes {
    let out = bytes.new()
    let n = bytes.length(index.data)
    bytes.append(out, n & 255)
    bytes.append(out, (n >> 8) & 255)
    bytes.append(out, (n >> 16) & 255)
    bytes.append(out, (n >> 24) & 255)
    bytes.append_bytes(out, index.data)
    let s = index.suffixes.length()
    bytes.append(out, s & 255)
    bytes.append(out, (s >> 8) & 255)
    bytes.append(out, (s >> 16) & 255)
    bytes.append(out, (s >> 24) & 255)
    let mutable i = 0
    while i < s {
        let v = index.suffixes[i]
        bytes.append(out, v & 255)
        bytes.append(out, (v >> 8) & 255)
        bytes.append(out, (v >> 16) & 255)
        bytes.append(out, (v >> 24) & 255)
        i += 1
    }
    return out
}

function suffixarray_read(data: Bytes) -> Result<SuffixIndex, Error> {
    if bytes.length(data) < 8 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "suffixarray: truncated index"))
    }
    let mutable pos = 0
    let n = (bytes.at(data, 0) & 255) | ((bytes.at(data, 1) & 255) << 8) | ((bytes.at(data, 2) & 255) << 16) | ((bytes.at(data, 3) & 255) << 24)
    pos = 4
    if pos + n + 4 > bytes.length(data) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "suffixarray: truncated data"))
    }
    let payload = bytes.slice(data, pos, pos + n)
    pos += n
    let s = (bytes.at(data, pos) & 255) | ((bytes.at(data, pos + 1) & 255) << 8) | ((bytes.at(data, pos + 2) & 255) << 16) | ((bytes.at(data, pos + 3) & 255) << 24)
    pos += 4
    if pos + s * 4 > bytes.length(data) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "suffixarray: truncated suffixes"))
    }
    let mutable suffixes: [integer] = []
    let mutable i = 0
    while i < s {
        let b = pos + i * 4
        let v = (bytes.at(data, b) & 255) | ((bytes.at(data, b + 1) & 255) << 8) | ((bytes.at(data, b + 2) & 255) << 16) | ((bytes.at(data, b + 3) & 255) << 24)
        suffixes.push(v)
        i += 1
    }
    return Result.ok(value: SuffixIndex(data: payload, suffixes: suffixes))
}

function suffixarray_index_bytes(index: SuffixIndex) -> Bytes {
    return index.data
}

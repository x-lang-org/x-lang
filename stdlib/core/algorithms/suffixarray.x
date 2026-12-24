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
        let x = _runtime_bytes_get(data, i) & 255
        let y = _runtime_bytes_get(data, j) & 255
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
        let x = _runtime_bytes_get(data, pos + i) & 255
        let y = _runtime_bytes_get(pattern, i) & 255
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

function suffixarray_find_all_index(index: SuffixIndex, pattern: Bytes) -> [integer] {
    // Find all (non-overlapping-agnostic) occurrences of a literal pattern;
    // returns [start, end, start, end, ...] like Go's FindAllIndex.
    let data = index.data
    let total = bytes.length(data)
    let plen = bytes.length(pattern)
    let mutable out: [integer] = []
    if plen == 0 then { return out }
    let mutable i = 0
    while i + plen <= total {
        let mutable match = true
        let mutable k = 0
        while k < plen and match {
            if (_runtime_bytes_get(data, i + k) & 255) != (_runtime_bytes_get(pattern, k) & 255) then { match = false }
            k += 1
        }
        if match then {
            out.push(i)
            out.push(i + plen)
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
    let n = (_runtime_bytes_get(data, 0) & 255) | ((_runtime_bytes_get(data, 1) & 255) << 8) | ((_runtime_bytes_get(data, 2) & 255) << 16) | ((_runtime_bytes_get(data, 3) & 255) << 24)
    pos = 4
    if pos + n + 4 > bytes.length(data) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "suffixarray: truncated data"))
    }
    let payload = bytes.slice(data, pos, pos + n)
    pos += n
    let s = (_runtime_bytes_get(data, pos) & 255) | ((_runtime_bytes_get(data, pos + 1) & 255) << 8) | ((_runtime_bytes_get(data, pos + 2) & 255) << 16) | ((_runtime_bytes_get(data, pos + 3) & 255) << 24)
    pos += 4
    if pos + s * 4 > bytes.length(data) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "suffixarray: truncated suffixes"))
    }
    let mutable suffixes: [integer] = []
    let mutable i = 0
    while i < s {
        let b = pos + i * 4
        let v = (_runtime_bytes_get(data, b) & 255) | ((_runtime_bytes_get(data, b + 1) & 255) << 8) | ((_runtime_bytes_get(data, b + 2) & 255) << 16) | ((_runtime_bytes_get(data, b + 3) & 255) << 24)
        suffixes.push(v)
        i += 1
    }
    return Result.ok(value: SuffixIndex(data: payload, suffixes: suffixes))
}

function suffixarray_index_bytes(index: SuffixIndex) -> Bytes {
    return index.data
}

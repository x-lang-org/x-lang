module std.internal.bytealg

import std.unsafe

export function make_no_zero(n: integer) -> [byte] {
    return ([byte])::with_length(n)
}

export function compare(a: [byte], b: [byte]) -> integer {
    let mutable min_len = a.length()
    if b.length() < min_len {
        min_len = b.length()
    }
    let mutable i = 0
    while i < min_len {
        if a[i] < b[i] {
            return -1
        }
        if a[i] > b[i] {
            return 1
        }
        i += 1
    }
    if a.length() < b.length() {
        return -1
    }
    if a.length() > b.length() {
        return 1
    }
    return 0
}

function abigen_runtime_cmpstring(a: string, b: string) -> integer {
    if a < b {
        return -1
    }
    if a > b {
        return 1
    }
    return 0
}

export function count(b: [byte], c: byte) -> integer {
    return count_generic(b, c)
}

export function count_string(s: string, c: byte) -> integer {
    return count_generic_string(s, c)
}

function abigen_runtime_memequal(a: unsafe::Pointer, b: unsafe::Pointer, size: uintptr) -> boolean {
    if a == b or size == 0 {
        return true
    }
    let sa = unsafe::slice(a as &byte, size as integer)
    let sb = unsafe::slice(b as &byte, size as integer)
    let mutable i = 0
    while i < (size as integer) {
        if sa[i] != sb[i] {
            return false
        }
        i += 1
    }
    return true
}

function abigen_runtime_memequal_varlen(a: unsafe::Pointer, b: unsafe::Pointer) -> boolean {
    return a == b
}

export function index(a: [byte], b: [byte]) -> integer {
    let n = b.length()
    if n == 0 {
        return 0
    }
    if n == 1 {
        return index_byte(a, b[0])
    }
    if n > a.length() {
        return -1
    }
    let limit = a.length() - n
    let c0 = b[0]
    let mutable i = 0
    while i <= limit {
        if a[i] == c0 {
            let mutable match_ok = true
            let mutable j = 1
            while j < n {
                if a[i + j] != b[j] {
                    match_ok = false
                    break
                }
                j += 1
            }
            if match_ok {
                return i
            }
        }
        i += 1
    }
    return -1
}

export function index_string(a: string, b: string) -> integer {
    let n = b.length()
    if n == 0 {
        return 0
    }
    if n == 1 {
        return index_byte_string(a, b[0])
    }
    if n > a.length() {
        return -1
    }
    let limit = a.length() - n
    let c0 = b[0]
    let mutable i = 0
    while i <= limit {
        if a[i] == c0 {
            let mutable match_ok = true
            let mutable j = 1
            while j < n {
                if a[i + j] != b[j] {
                    match_ok = false
                    break
                }
                j += 1
            }
            if match_ok {
                return i
            }
        }
        i += 1
    }
    return -1
}

export function index_byte(b: [byte], c: byte) -> integer {
    let mutable i = 0
    while i < b.length() {
        if b[i] == c {
            return i
        }
        i += 1
    }
    return -1
}

export function index_byte_string(s: string, c: byte) -> integer {
    let mutable i = 0
    while i < s.length() {
        if s[i] == c {
            return i
        }
        i += 1
    }
    return -1
}

// LangArena: Distance::Jaro (port of the LangArena C reference, MIT).
// 1,000 random pairs of 'a'..'j' strings (lengths 4..53) are generated
// once from the RNG; each run computes Jaro similarity and accumulates
// (uint32)(jaro * 1000) over 780 measured + 156 warm-up runs.
import helper

let j_count = 1000
let j_maxlen = 53
let j_s1 = array_filled_int(53000, 0)
let j_s2 = array_filled_int(53000, 0)
let j_len1 = array_filled_int(1000, 0)
let j_len2 = array_filled_int(1000, 0)
let j_m1 = array_filled_int(53, 0)
let j_m2 = array_filled_int(53, 0)

function jaro_calc(p: integer) -> Float {
    let off = p * j_maxlen
    let len1 = j_len1[p]
    let len2 = j_len2[p]
    let mutable maxlen = len1
    if len2 > maxlen { maxlen = len2 }
    let mutable md = maxlen / 2 - 1
    if md < 0 { md = 0 }
    let mutable i = 0
    while i < len1 {
        j_m1[i] = 0
        i = i + 1
    }
    i = 0
    while i < len2 {
        j_m2[i] = 0
        i = i + 1
    }
    let mutable matches = 0
    i = 0
    while i < len1 {
        let mutable start = 0
        if i > md { start = i - md }
        let last = i + md
        let mutable end = last
        if len2 - 1 < last { end = len2 - 1 }
        let mutable j = start
        let mutable found = false
        while j <= end && !found {
            if j_m2[j] == 0 && j_s1[off + i] == j_s2[off + j] {
                j_m1[i] = 1
                j_m2[j] = 1
                matches = matches + 1
                found = true
            }
            j = j + 1
        }
        i = i + 1
    }
    if matches == 0 { return 0.0 }
    let mutable transpositions = 0
    let mutable k = 0
    i = 0
    while i < len1 {
        if j_m1[i] == 1 {
            while k < len2 && j_m2[k] == 0 {
                k = k + 1
            }
            if k < len2 {
                if j_s1[off + i] != j_s2[off + k] {
                    transpositions = transpositions + 1
                }
                k = k + 1
            }
        }
        i = i + 1
    }
    transpositions = transpositions / 2
    let m = matches as Float
    return (m / (len1 as Float) + m / (len2 as Float) +
            ((matches - transpositions) as Float) / m) / 3.0
}

function main() -> integer {
    helper_reset()
    let mutable p = 0
    while p < j_count {
        let l1 = helper_next_int(50) + 4
        let l2 = helper_next_int(50) + 4
        j_len1[p] = l1
        j_len2[p] = l2
        let off = p * j_maxlen
        let mutable j = 0
        while j < l1 {
            j_s1[off + j] = 97 + helper_next_int(10)
            j = j + 1
        }
        j = 0
        while j < l2 {
            j_s2[off + j] = 97 + helper_next_int(10)
            j = j + 1
        }
        p = p + 1
    }
    let iterations = 780
    let warmup = (iterations * 2) / 10
    let mutable checksum = 0
    let mutable run = 0
    while run < warmup + iterations {
        if run == warmup { helper_reset() }
        p = 0
        while p < j_count {
            checksum = (checksum + ((jaro_calc(p) * 1000.0) as integer)) & 4294967295
            p = p + 1
        }
        run = run + 1
    }
    print_checksum(checksum)
    return 0
}

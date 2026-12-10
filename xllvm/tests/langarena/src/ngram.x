// LangArena: Distance::NGram (port of the LangArena C reference, MIT).
// 10 random pairs of 'a'..'j' strings (lengths up to 20,003); 4-gram
// multiset Jaccard similarity per pair; (uint32)(sim * 1000) accumulates.
// Generated strings only use ten letters, so grams map to 0..9999 and a
// direct counting table replaces the reference's uthash.
import helper

let ng_count = 10
let ng_maxlen = 20003
let ng_s1 = array_filled_int(200030, 0)
let ng_s2 = array_filled_int(200030, 0)
let ng_len1 = array_filled_int(10, 0)
let ng_len2 = array_filled_int(10, 0)
let ng_c1 = array_filled_int(10000, 0)
let ng_c2 = array_filled_int(10000, 0)
let ng_t1 = array_filled_int(20010, 0)
let ng_t2 = array_filled_int(20010, 0)

function ng_calc(p: integer) -> Float {
    let off = p * ng_maxlen
    let len1 = ng_len1[p]
    let len2 = ng_len2[p]
    if len1 < 4 || len2 < 4 { return 0.0 }
    let mutable distinct1 = 0
    let mutable i = 0
    while i + 3 < len1 {
        let idx = (ng_s1[off + i] - 97) * 1000 + (ng_s1[off + i + 1] - 97) * 100 +
                  (ng_s1[off + i + 2] - 97) * 10 + (ng_s1[off + i + 3] - 97)
        if ng_c1[idx] == 0 {
            ng_c1[idx] = 1
            ng_t1[distinct1] = idx
            distinct1 = distinct1 + 1
        } else {
            ng_c1[idx] = ng_c1[idx] + 1
        }
        i = i + 1
    }
    let mutable distinct2 = 0
    let mutable intersection = 0
    i = 0
    while i + 3 < len2 {
        let idx = (ng_s2[off + i] - 97) * 1000 + (ng_s2[off + i + 1] - 97) * 100 +
                  (ng_s2[off + i + 2] - 97) * 10 + (ng_s2[off + i + 3] - 97)
        if ng_c2[idx] == 0 {
            ng_c2[idx] = 1
            ng_t2[distinct2] = idx
            distinct2 = distinct2 + 1
        } else {
            ng_c2[idx] = ng_c2[idx] + 1
        }
        if ng_c1[idx] > 0 && ng_c2[idx] <= ng_c1[idx] {
            intersection = intersection + 1
        }
        i = i + 1
    }
    let total = distinct1 + distinct2
    let mutable sim = 0.0
    if total > 0 { sim = (intersection as Float) / (total as Float) }
    i = 0
    while i < distinct1 {
        ng_c1[ng_t1[i]] = 0
        i = i + 1
    }
    i = 0
    while i < distinct2 {
        ng_c2[ng_t2[i]] = 0
        i = i + 1
    }
    return sim
}

function main() -> integer {
    helper_reset()
    let mutable p = 0
    while p < ng_count {
        let l1 = helper_next_int(20000) + 4
        let l2 = helper_next_int(20000) + 4
        ng_len1[p] = l1
        ng_len2[p] = l2
        let off = p * ng_maxlen
        let mutable j = 0
        while j < l1 {
            ng_s1[off + j] = 97 + helper_next_int(10)
            j = j + 1
        }
        j = 0
        while j < l2 {
            ng_s2[off + j] = 97 + helper_next_int(10)
            j = j + 1
        }
        p = p + 1
    }
    let iterations = 100
    let warmup = (iterations * 2) / 10
    let mutable checksum = 0
    let mutable run = 0
    while run < warmup + iterations {
        if run == warmup { helper_reset() }
        p = 0
        while p < ng_count {
            checksum = (checksum + ((ng_calc(p) * 1000.0) as integer)) & 4294967295
            p = p + 1
        }
        run = run + 1
    }
    print_checksum(checksum)
    return 0
}

// Shared Burrows-Wheeler transform/inverse for the LangArena Compress::BWT*
// tasks (port of compress.c from LangArena's C reference, MIT).  The
// suffix array is built with the reference's doubling algorithm over cyclic
// rotations, using counting sorts on (rank[i], rank[(i+k) % n]).
import helper

let bw_max = 1000010
let mutable bw_in = array_filled_int(1000010, 0)
let mutable bw_out = array_filled_int(1000010, 0)
let mutable bw_dec = array_filled_int(1000010, 0)
let mutable bw_sa = array_filled_int(1000010, 0)
let mutable bw_tmp = array_filled_int(1000010, 0)
let mutable bw_rank = array_filled_int(1000010, 0)
let mutable bw_nrank = array_filled_int(1000010, 0)
let mutable bw_count = array_filled_int(1000011, 0)
let mutable bw_p1 = array_filled_int(1000010, 0)
let mutable bw_p2 = array_filled_int(1000010, 0)
let mutable bw_next = array_filled_int(1000010, 0)
let mutable bw_orig = 0

function bw_generate(n: integer) -> unit {
    let pattern = "ABRACADABRA"
    let mutable i = 0
    while i < n {
        bw_in[i] = pattern[i % 11]
        i = i + 1
    }
    return
}

function bw_transform(n: integer) -> unit {
    let mutable i = 0
    while i < n {
        bw_sa[i] = i
        i = i + 1
    }
    let mutable i2 = 0
    while i2 < 256 {
        bw_count[i2] = 0
        i2 = i2 + 1
    }
    i = 0
    while i < n {
        bw_count[bw_in[bw_sa[i]]] = bw_count[bw_in[bw_sa[i]]] + 1
        i = i + 1
    }
    let mutable sum = 0
    i = 0
    while i < 256 {
        let c = bw_count[i]
        bw_count[i] = sum
        sum = sum + c
        i = i + 1
    }
    i = 0
    while i < n {
        let c = bw_in[bw_sa[i]]
        let pos = bw_count[c]
        bw_tmp[pos] = bw_sa[i]
        bw_count[c] = pos + 1
        i = i + 1
    }
    i = 0
    while i < n {
        bw_sa[i] = bw_tmp[i]
        i = i + 1
    }
    if n > 1 {
        let mutable current_rank = 0
        let mutable prev_char = bw_in[bw_sa[0]]
        i = 0
        while i < n {
            let idx = bw_sa[i]
            let curr_char = bw_in[idx]
            if curr_char != prev_char {
                current_rank = current_rank + 1
                prev_char = curr_char
            }
            bw_rank[idx] = current_rank
            i = i + 1
        }
        let mutable k = 1
        while k < n {
            i = 0
            while i < n {
                bw_p1[i] = bw_rank[i]
                bw_p2[i] = bw_rank[(i + k) % n]
                i = i + 1
            }
            let mutable c2 = 0
            while c2 <= n {
                bw_count[c2] = 0
                c2 = c2 + 1
            }
            i = 0
            while i < n {
                bw_count[bw_p2[bw_sa[i]]] = bw_count[bw_p2[bw_sa[i]]] + 1
                i = i + 1
            }
            i = 1
            while i <= n {
                bw_count[i] = bw_count[i] + bw_count[i - 1]
                i = i + 1
            }
            i = 0
            while i < n {
                bw_tmp[i] = bw_sa[i]
                i = i + 1
            }
            i = n - 1
            while i >= 0 {
                let key = bw_p2[bw_tmp[i]]
                bw_count[key] = bw_count[key] - 1
                bw_sa[bw_count[key]] = bw_tmp[i]
                i = i - 1
            }
            c2 = 0
            while c2 <= n {
                bw_count[c2] = 0
                c2 = c2 + 1
            }
            i = 0
            while i < n {
                bw_count[bw_p1[bw_sa[i]]] = bw_count[bw_p1[bw_sa[i]]] + 1
                i = i + 1
            }
            i = 1
            while i <= n {
                bw_count[i] = bw_count[i] + bw_count[i - 1]
                i = i + 1
            }
            i = 0
            while i < n {
                bw_tmp[i] = bw_sa[i]
                i = i + 1
            }
            i = n - 1
            while i >= 0 {
                let key = bw_p1[bw_tmp[i]]
                bw_count[key] = bw_count[key] - 1
                bw_sa[bw_count[key]] = bw_tmp[i]
                i = i - 1
            }
            bw_nrank[bw_sa[0]] = 0
            i = 1
            while i < n {
                let pv = bw_sa[i - 1]
                let cv = bw_sa[i]
                let mutable add = 0
                if bw_p1[pv] != bw_p1[cv] || bw_p2[pv] != bw_p2[cv] {
                    add = 1
                }
                bw_nrank[cv] = bw_nrank[pv] + add
                i = i + 1
            }
            i = 0
            while i < n {
                bw_rank[i] = bw_nrank[i]
                i = i + 1
            }
            k = k * 2
        }
    }
    bw_orig = 0
    i = 0
    while i < n {
        let suffix = bw_sa[i]
        if suffix == 0 {
            bw_out[i] = bw_in[n - 1]
            bw_orig = i
        } else {
            bw_out[i] = bw_in[suffix - 1]
        }
        i = i + 1
    }
    return
}

function bw_inverse(n: integer) -> unit {
    let mutable i = 0
    while i < 256 {
        bw_count[i] = 0
        i = i + 1
    }
    i = 0
    while i < n {
        bw_count[bw_out[i]] = bw_count[bw_out[i]] + 1
        i = i + 1
    }
    let mutable total = 0
    i = 0
    while i < 256 {
        let c = bw_count[i]
        bw_count[i] = total
        total = total + c
        i = i + 1
    }
    i = 0
    while i < 256 {
        bw_rank[i] = 0
        i = i + 1
    }
    i = 0
    while i < n {
        let byte = bw_out[i]
        let pos = bw_count[byte] + bw_rank[byte]
        bw_next[pos] = i
        bw_rank[byte] = bw_rank[byte] + 1
        i = i + 1
    }
    let mutable idx = bw_orig
    i = 0
    while i < n {
        idx = bw_next[idx]
        bw_dec[i] = bw_out[idx]
        i = i + 1
    }
    return
}

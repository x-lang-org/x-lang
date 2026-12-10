// LangArena: CLBG::Fannkuchredux (port of the LangArena C reference, MIT).
// n = 8; the reference accumulates checksum*100 + max_flips over warm-up
// and measured runs (840 total) and expects 135762480.
import helper

let fk_perm1 = array_filled_int(32, 0)
let fk_perm = array_filled_int(32, 0)
let fk_count = array_filled_int(32, 0)
let mutable fk_checksum = 0
let mutable fk_max_flips = 0

function fk_calculate(n: integer) -> unit {
    let mutable i = 0
    while i < n {
        fk_perm1[i] = i
        i = i + 1
    }
    fk_max_flips = 0
    fk_checksum = 0
    let mutable perm_count = 0
    let mutable r = n
    let mutable done = false
    while !done {
        while r > 1 {
            fk_count[r - 1] = r
            r = r - 1
        }
        i = 0
        while i < n {
            fk_perm[i] = fk_perm1[i]
            i = i + 1
        }
        let mutable flips = 0
        let mutable k = fk_perm[0]
        while k != 0 {
            let k2 = (k + 1) >> 1
            let mutable j = 0
            while j < k2 {
                let idx = k - j
                let tmp = fk_perm[j]
                fk_perm[j] = fk_perm[idx]
                fk_perm[idx] = tmp
                j = j + 1
            }
            flips = flips + 1
            k = fk_perm[0]
        }
        if flips > fk_max_flips { fk_max_flips = flips }
        if perm_count % 2 == 0 { fk_checksum = fk_checksum + flips }
        else { fk_checksum = fk_checksum - flips }
        let mutable rotating = true
        while rotating {
            if r == n {
                done = true
                rotating = false
            } else {
                let perm0 = fk_perm1[0]
                i = 0
                while i < r {
                    fk_perm1[i] = fk_perm1[i + 1]
                    i = i + 1
                }
                fk_perm1[r] = perm0
                fk_count[r] = fk_count[r] - 1
                if fk_count[r] > 0 { rotating = false }
                else { r = r + 1 }
            }
        }
        perm_count = perm_count + 1
    }
    return
}

function main() -> integer {
    let n = 8
    let iterations = 700
    let warmup = (iterations * 2) / 10
    let mutable checksum = 0
    let mutable run = 0
    while run < warmup + iterations {
        if run == warmup { helper_reset() }
        fk_calculate(n)
        checksum = (checksum + fk_checksum * 100 + fk_max_flips) & 4294967295
        run = run + 1
    }
    print_checksum(checksum)
    return 0
}

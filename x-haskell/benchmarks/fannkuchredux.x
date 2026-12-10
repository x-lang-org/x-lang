// fannkuchredux -- The Computer Language Benchmarks Game
// Pancake flips over all permutations of [0..n).

constant MAXP: integer = 12

function first_permutation(perm: [integer], count: [integer], length: integer, idx_in: integer, factorials: [integer]) -> unit {
    let pp: [integer] = array_filled_int(MAXP, 0)
    let p: [integer] = array_filled_int(MAXP, 0)
    let mutable t: integer = 0
    while t < MAXP {
        p[t] = t
        t += 1
    }
    let mutable idx: integer = idx_in
    let mutable i: integer = length - 1
    while i > 0 {
        let d: integer = idx / factorials[i]
        count[i] = d
        idx = idx % factorials[i]
        let mutable j: integer = 0
        while j <= i {
            pp[j] = p[j]
            j += 1
        }
        let mutable k: integer = 0
        while k <= i {
            if k + d <= i {
                p[k] = pp[k + d]
            } else {
                p[k] = pp[k + d - i - 1]
            }
            k += 1
        }
        i -= 1
    }
    let mutable m: integer = 0
    while m < length {
        perm[m] = p[m]
        m += 1
    }
}

function next_permutation(perm: [integer], count: [integer]) -> unit {
    let first: integer = perm[0]
    perm[0] = perm[1]
    perm[1] = first
    count[1] += 1
    let mutable i: integer = 1
    let mutable done: boolean = false
    while !done && count[i] > i {
        count[i] = 0
        i += 1
        if i >= MAXP {
            done = true
        } else {
            count[i] += 1
            let held: integer = perm[0]
            let mutable j: integer = 0
            while j < i {
                perm[j] = perm[j + 1]
                j += 1
            }
            perm[i] = held
        }
    }
}

function count_flips(perm: [integer], data: [integer], length: integer) -> integer {
    let mutable k: integer = 0
    while k < length {
        data[k] = perm[k]
        k += 1
    }
    let mutable flips: integer = 0
    let mutable f: integer = data[0]
    if f > 0 {
        let mutable done: boolean = false
        while !done {
            // reverse data[0..f]
            let mutable lo: integer = 0
            let mutable hi: integer = f
            while lo < hi {
                let tmp: integer = data[lo]
                data[lo] = data[hi]
                data[hi] = tmp
                lo += 1
                hi -= 1
            }
            flips += 1
            f = data[0]
            if f == 0 {
                done = true
            }
        }
    }
    flips
}

let n: integer = if arg_count() > 0 { parse_int(arg_at(1)) } else { 7 }

let factorials: [integer] = array_filled_int(MAXP + 1, 0)
factorials[0] = 1
let mutable fi: integer = 1
while fi <= n {
    factorials[fi] = factorials[fi - 1] * fi
    fi += 1
}

let perm: [integer] = array_filled_int(MAXP, 0)
let count: [integer] = array_filled_int(MAXP, 0)
let data: [integer] = array_filled_int(MAXP, 0)

first_permutation(perm, count, n, 0, factorials)

let total: integer = factorials[n]
let mutable maxflips: integer = 0
let mutable checksum: integer = 0
let mutable idx: integer = 0
while idx < total {
    let flips: integer = count_flips(perm, data, n)
    if flips > maxflips {
        maxflips = flips
    }
    if idx % 2 == 0 {
        checksum += flips
    } else {
        checksum -= flips
    }
    next_permutation(perm, count)
    idx += 1
}

println(checksum)
println("Pfannkuchen(" + n + ") = " + maxflips)

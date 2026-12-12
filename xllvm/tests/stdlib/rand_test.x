// rand acceptance tests.
//
// Expected output is generated from the reference model that reproduces all
// 280 rows of Go's src/math/rand/regress_test.go.  Every group reseeds with 0
// exactly as TestRegress does.  Floats print in shortest round-trip form
// ('g', -1): 64-bit for Float64/ExpFloat64/NormFloat64, 32-bit for Float32,
// which is the precision Go's golden float32 literals carry.

import std.math.rand
import std.math
import std.strconv

const t_int31n: [integer] = [1, 10, 32, 1048576, 1048577, 1000000000, 1073741824, 2147483646, 2147483647]
const t_int64n: [integer] = [1, 10, 32, 1048576, 1048577, 1000000000, 1073741824, 2147483646, 2147483647, 1000000000000000000, 1152921504606846976, 9223372036854775806, 9223372036854775807]
const t_perm: [integer] = [0, 1, 5, 8, 9, 10, 16]
const t_read: [integer] = [1, 7, 8, 9, 10]

let t_arr: [integer] = []
let t_swaps: integer = 0

function g(x: float) -> string {
    return strconv.format_float(x, 103, -1, 64)
}

function g32(x: float) -> string {
    return strconv.format_float(x, 103, -1, 32)
}

function u(x: integer) -> string {
    return strconv.format_uint(x, 10)
}

function join(a: [integer]) -> string {
    let s = ""
    let i = 0
    while i < a.length() {
        if i > 0 {
            s = s + " "
        }
        s = s + strconv.itoa(a[i])
        i = i + 1
    }
    return s
}

function swap_arr(i: integer, j: integer) -> unit {
    let t = t_arr[i]
    t_arr[i] = t_arr[j]
    t_arr[j] = t
    return
}

function swap_count(i: integer, j: integer) -> unit {
    t_swaps = t_swaps + 1
    return
}

function main() -> integer {
    let r = rand.Rand(0)
    let i = 0

    // ExpFloat64
    r.seed(0)
    i = 0
    while i < 20 {
        println(g(r.exp_float64()))
        i = i + 1
    }

    // Float32
    r.seed(0)
    i = 0
    while i < 20 {
        println(g32(r.float32()))
        i = i + 1
    }

    // Float64
    r.seed(0)
    i = 0
    while i < 20 {
        println(g(r.float64()))
        i = i + 1
    }

    // Int
    r.seed(0)
    i = 0
    while i < 20 {
        println(strconv.itoa(r.int()))
        i = i + 1
    }

    // Int31
    r.seed(0)
    i = 0
    while i < 20 {
        println(strconv.itoa(r.int31()))
        i = i + 1
    }

    // Int31n
    r.seed(0)
    i = 0
    while i < 20 {
        println(strconv.itoa(r.int31n(t_int31n[i % 9])))
        i = i + 1
    }

    // Int63
    r.seed(0)
    i = 0
    while i < 20 {
        println(strconv.itoa(r.int63()))
        i = i + 1
    }

    // Int63n
    r.seed(0)
    i = 0
    while i < 20 {
        println(strconv.itoa(r.int63n(t_int64n[i % 13])))
        i = i + 1
    }

    // Intn
    r.seed(0)
    i = 0
    while i < 20 {
        println(strconv.itoa(r.intn(t_int64n[i % 13])))
        i = i + 1
    }

    // NormFloat64
    r.seed(0)
    i = 0
    while i < 20 {
        println(g(r.norm_float64()))
        i = i + 1
    }

    // Perm
    r.seed(0)
    i = 0
    while i < 20 {
        println(join(r.perm(t_perm[i % 7])))
        i = i + 1
    }

    // Read
    r.seed(0)
    i = 0
    while i < 20 {
        let p: [integer] = []
        while p.length() < t_read[i % 5] {
            p.push(0)
        }
        r.read(p)
        println(join(p))
        i = i + 1
    }

    // Uint32
    r.seed(0)
    i = 0
    while i < 20 {
        println(strconv.itoa(r.uint32()))
        i = i + 1
    }

    // Uint64 (formatted as its unsigned bit pattern)
    r.seed(0)
    i = 0
    while i < 20 {
        println(u(r.uint64()))
        i = i + 1
    }

    // Shuffle: n=10 with seed 1, then n=0 and n=1 must never call swap.
    let r1 = rand.Rand(1)
    i = 0
    while i < 10 {
        t_arr.push(i)
        i = i + 1
    }
    r1.shuffle(10, swap_arr)
    println(join(t_arr))
    r1.shuffle(0, swap_count)
    println(strconv.itoa(t_swaps))
    r1.shuffle(1, swap_count)
    println(strconv.itoa(t_swaps))

    // NewZipf validity (values from Go's zipf_test.go).
    let z = rand.new_zipf(r, math.nan(), 1.0, 10)
    if z == null {
        println("nil")
    } else {
        println("ok")
    }
    z = rand.new_zipf(r, math.inf(1), 1.0, 10)
    if z == null {
        println("nil")
    } else {
        println("ok")
    }
    z = rand.new_zipf(r, math.inf(0 - 1), 1.0, 10)
    if z == null {
        println("nil")
    } else {
        println("ok")
    }
    z = rand.new_zipf(r, 2.0, math.nan(), 10)
    if z == null {
        println("nil")
    } else {
        println("ok")
    }
    z = rand.new_zipf(r, 2.0, math.inf(1), 10)
    if z == null {
        println("nil")
    } else {
        println("ok")
    }
    z = rand.new_zipf(r, 2.0, math.inf(0 - 1), 10)
    if z == null {
        println("nil")
    } else {
        println("ok")
    }
    z = rand.new_zipf(r, math.nan(), math.nan(), 10)
    if z == null {
        println("nil")
    } else {
        println("ok")
    }
    z = rand.new_zipf(r, math.inf(1), math.inf(1), 10)
    if z == null {
        println("nil")
    } else {
        println("ok")
    }
    z = rand.new_zipf(r, 1.0, 1.0, 10)
    if z == null {
        println("nil")
    } else {
        println("ok")
    }
    z = rand.new_zipf(r, 0.0, 1.0, 10)
    if z == null {
        println("nil")
    } else {
        println("ok")
    }
    z = rand.new_zipf(r, 2.0, math.nextafter(1.0, 0.0), 10)
    if z == null {
        println("nil")
    } else {
        println("ok")
    }
    z = rand.new_zipf(r, 2.0, 0.0, 10)
    if z == null {
        println("nil")
    } else {
        println("ok")
    }
    z = rand.new_zipf(r, math.nextafter(1.0, 2.0), 1.0, 10)
    if z == null {
        println("nil")
    } else {
        println("ok")
    }
    z = rand.new_zipf(r, 2.0, 1.0, 10)
    if z == null {
        println("nil")
    } else {
        println("ok")
    }
    z = rand.new_zipf(r, 2.0, 2.0, 10)
    if z == null {
        println("nil")
    } else {
        println("ok")
    }

    // Zipf draws: 10 values with s=2, v=1, imax=10 from seed 1.
    let zr = rand.new_zipf(rand.Rand(1), 2.0, 1.0, 10)
    i = 0
    while i < 10 {
        println(strconv.itoa(zr.uint64()))
        i = i + 1
    }

    // Uniformity: 10000 draws of Intn(10) from seed 42.
    let r3 = rand.Rand(42)
    let cnt: [integer] = []
    i = 0
    while i < 10 {
        cnt.push(0)
        i = i + 1
    }
    i = 0
    while i < 10000 {
        let k = r3.intn(10)
        cnt[k] = cnt[k] + 1
        i = i + 1
    }
    println(join(cnt))

    0
}

// pidigits -- The Computer Language Benchmarks Game
//
// Gibbons' unbounded spigot (the "step-by-step" algorithm the benchmark
// asks for), with a small signed bignum arithmetic layer written in X.
//
// Bignum representation: [sign, limb0, limb1, ...] where sign is -1, 0 or
// 1 and limbs are little-endian base 10^9.  The spigot only needs
// add/subtract/compare, multiplication by a small integer, and division
// by a bignum whose quotient is a single digit -- the latter is done by
// repeated subtraction, so no general long division is required.
//
// The official correctness input is N = 27; the program accepts any N.

constant BASE: integer = 1000000000

function b_zero() -> [integer] {
    let z: [integer] = [0]
    z
}

function b_from_int(v: integer) -> [integer] {
    if v == 0 {
        b_zero()
    } else {
        let mutable s: integer = 1
        let mutable x: integer = v
        if v < 0 {
            s = 0 - 1
            x = 0 - v
        }
        let r: [integer] = [s]
        while x > 0 {
            push(r, x % BASE)
            x = x / BASE
        }
        r
    }
}

function b_copy(a: [integer]) -> [integer] {
    let r: [integer] = []
    let mutable i: integer = 0
    while i < len(a) {
        push(r, a[i])
        i += 1
    }
    r
}

function b_neg(a: [integer]) -> [integer] {
    let r: [integer] = [0 - a[0]]
    let mutable i: integer = 1
    while i < len(a) {
        push(r, a[i])
        i += 1
    }
    r
}

// compare magnitudes (limbs only; arrays normalized, no high zero limbs)
function mag_cmp(a: [integer], b: [integer]) -> integer {
    let la: integer = len(a) - 1
    let lb: integer = len(b) - 1
    if la != lb {
        if la > lb { 1 } else { 0 - 1 }
    } else {
        let mutable i: integer = la
        let mutable res: integer = 0
        while i >= 1 && res == 0 {
            if a[i] != b[i] {
                if a[i] > b[i] { res = 1 } else { res = 0 - 1 }
            }
            i -= 1
        }
        res
    }
}

function b_cmp(a: [integer], b: [integer]) -> integer {
    if a[0] != b[0] {
        if a[0] > b[0] { 1 } else { 0 - 1 }
    } else if a[0] == 0 {
        0
    } else {
        let c: integer = mag_cmp(a, b)
        if a[0] > 0 { c } else { 0 - c }
    }
}

function mag_add(a: [integer], b: [integer], sign: integer) -> [integer] {
    let r: [integer] = [sign]
    let mutable n: integer = len(a) - 1
    if len(b) - 1 > n {
        n = len(b) - 1
    }
    let mutable carry: integer = 0
    let mutable i: integer = 0
    while i < n {
        let mutable va: integer = 0
        if i + 1 < len(a) {
            va = a[i + 1]
        }
        let mutable vb: integer = 0
        if i + 1 < len(b) {
            vb = b[i + 1]
        }
        let s: integer = va + vb + carry
        push(r, s % BASE)
        carry = s / BASE
        i += 1
    }
    if carry > 0 {
        push(r, carry)
    }
    r
}

// |a| - |b| with |a| > |b| (sign of the result supplied by the caller)
function mag_sub(a: [integer], b: [integer], sign: integer) -> [integer] {
    let r: [integer] = [sign]
    let mutable borrow: integer = 0
    let mutable i: integer = 1
    while i < len(a) {
        let mutable vb: integer = 0
        if i < len(b) {
            vb = b[i]
        }
        let mutable d: integer = a[i] - vb - borrow
        if d < 0 {
            d += BASE
            borrow = 1
        } else {
            borrow = 0
        }
        push(r, d)
        i += 1
    }
    let mutable last: integer = len(r) - 1
    while last > 1 && r[last] == 0 {
        last -= 1
    }
    let out: [integer] = []
    let mutable j: integer = 0
    while j <= last {
        push(out, r[j])
        j += 1
    }
    out
}

function b_add(a: [integer], b: [integer]) -> [integer] {
    if a[0] == 0 {
        b_copy(b)
    } else if b[0] == 0 {
        b_copy(a)
    } else if a[0] == b[0] {
        mag_add(a, b, a[0])
    } else {
        let c: integer = mag_cmp(a, b)
        if c == 0 {
            b_zero()
        } else if c > 0 {
            mag_sub(a, b, a[0])
        } else {
            mag_sub(b, a, b[0])
        }
    }
}

function b_sub(a: [integer], b: [integer]) -> [integer] {
    b_add(a, b_neg(b))
}

function b_mul_small(a: [integer], k: integer) -> [integer] {
    if k == 0 || a[0] == 0 {
        b_zero()
    } else {
        let mutable sign: integer = a[0]
        let mutable kk: integer = k
        if kk < 0 {
            sign = 0 - sign
            kk = 0 - kk
        }
        let r: [integer] = [sign]
        let mutable carry: integer = 0
        let mutable i: integer = 1
        while i < len(a) {
            let p: integer = a[i] * kk + carry
            push(r, p % BASE)
            carry = p / BASE
            i += 1
        }
        if carry > 0 {
            push(r, carry)
        }
        r
    }
}

// floor(a / b) for b > 0; the spigot's quotients are single digits, so
// repeated subtraction is enough.
function b_div(a: [integer], b: [integer]) -> integer {
    if b[0] == 0 {
        0
    } else {
        let neg: boolean = a[0] < 0
        let mutable rem: [integer] = a
        if neg {
            rem = b_neg(a)
        }
        let mutable q: integer = 0
        while b_cmp(rem, b) >= 0 {
            rem = b_sub(rem, b)
            q += 1
        }
        if neg && rem[0] != 0 {
            q = 0 - q - 1
        }
        q
    }
}

function extract(za: [integer], zb: [integer], zc: [integer], zd: [integer], j: integer) -> integer {
    let num: [integer] = b_add(b_mul_small(za, j), zb)
    let den: [integer] = b_add(b_mul_small(zc, j), zd)
    b_div(num, den)
}

let n: integer = if arg_count() > 0 { parse_int(arg_at(1)) } else { 100 }

let mutable za: [integer] = b_from_int(1)
let mutable zb: [integer] = b_zero()
let mutable zc: [integer] = b_zero()
let mutable zd: [integer] = b_from_int(1)

let mutable k: integer = 0
let mutable count: integer = 0
let mutable group: string = ""

while count < n {
    let mutable y: integer = extract(za, zb, zc, zd, 3)
    let mutable y4: integer = extract(za, zb, zc, zd, 4)
    while y != y4 {
        k += 1
        // z = compose(z, x_k) with x_k = (k, 4k+2, 0, 2k+1)
        let na: [integer] = b_mul_small(za, k)
        let nb: [integer] = b_add(b_mul_small(za, 4 * k + 2), b_mul_small(zb, 2 * k + 1))
        let nc: [integer] = b_mul_small(zc, k)
        let nd: [integer] = b_add(b_mul_small(zc, 4 * k + 2), b_mul_small(zd, 2 * k + 1))
        za = na
        zb = nb
        zc = nc
        zd = nd
        y = extract(za, zb, zc, zd, 3)
        y4 = extract(za, zb, zc, zd, 4)
    }
    // z = compose((10, -10*y, 0, 1), z)
    let na: [integer] = b_mul_small(za, 10)
    let nb: [integer] = b_add(b_mul_small(zb, 10), b_mul_small(zd, 0 - 10 * y))
    za = na
    zb = nb

    group = group + format_int(y)
    count += 1
    if count % 10 == 0 {
        println(group + "\t:" + format_int(count))
        group = ""
    }
}

if string_length(group) > 0 {
    while string_length(group) < 10 {
        group = group + " "
    }
    println(group + "\t:" + format_int(n))
}

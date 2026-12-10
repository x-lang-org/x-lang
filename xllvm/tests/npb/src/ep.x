// NAS Parallel Benchmarks 3.3 (serial) -- EP, class S.
// Port of NPB3.3-SER/EP/ep.f (NASA; permission granted for any use with
// reference to NPB 3.3).  Class S: m = 24, 2^24 Gaussian pairs generated
// from 2^25 uniform values in 256 batches of 2^16 pairs.
let ep_x = array_filled_double(131072, 0.0)
let ep_q = array_filled_int(16, 0)

// x_{k+1} = a * x_k (mod 2^46), identical to randlc/vranlc (randi8).
function ep_lcg(x0: integer, a0: integer) -> integer {
    return (x0 * a0) & 70368744177663
}

function main() -> integer {
    let nk = 65536
    let np = 256
    let a = 1220703125
    let s = 271828183
    let mutable d2m46 = 1.0
    let mutable e = 0
    while e < 46 {
        d2m46 = d2m46 * 0.5
        e = e + 1
    }
    // an = a^(2^(mk+1)) mod 2^46, mk = 16.
    let mutable t1 = a
    let mutable j = 0
    while j < 17 {
        t1 = ep_lcg(t1, t1)
        j = j + 1
    }
    let an = t1
    let mutable sx = 0.0
    let mutable sy = 0.0
    let mutable k = 1
    while k <= np {
        let mutable kk = k - 1
        let mutable s1 = s
        let mutable s2 = an
        while true {
            let ik = kk / 2
            if 2 * ik != kk { s1 = ep_lcg(s1, s2) }
            if ik == 0 { break }
            s2 = ep_lcg(s2, s2)
            kk = ik
        }
        let mutable lx = s1
        let mutable p = 0
        while p < 2 * nk {
            lx = ep_lcg(lx, a)
            ep_x[p] = d2m46 * (lx as Float)
            p = p + 1
        }
        let mutable i = 0
        while i < nk {
            let x1 = 2.0 * ep_x[2 * i] - 1.0
            let x2 = 2.0 * ep_x[2 * i + 1] - 1.0
            let t = x1 * x1 + x2 * x2
            if t <= 1.0 {
                let t2 = sqrt((0.0 - 2.0) * log(t) / t)
                let t3 = x1 * t2
                let t4 = x2 * t2
                let mutable lf = fabs(t3)
                let af = fabs(t4)
                if af > lf { lf = af }
                let l = lf as integer
                if l < 16 { ep_q[l] = ep_q[l] + 1 }
                sx = sx + t3
                sy = sy + t4
            }
            i = i + 1
        }
        k = k + 1
    }
    let sx_verify = -3247.834652034740
    let sy_verify = -6958.407078382297
    let eps = 0.00000001
    let sx_err = fabs((sx - sx_verify) / sx_verify)
    let sy_err = fabs((sy - sy_verify) / sy_verify)
    let mutable gc = 0
    let mutable qi = 0
    while qi < 10 {
        gc = gc + ep_q[qi]
        qi = qi + 1
    }
    let mutable counts = ""
    qi = 0
    while qi < 10 {
        if qi > 0 { counts = counts + " " }
        counts = counts + to_string(ep_q[qi])
        qi = qi + 1
    }
    println("EP Benchmark Results:")
    println("N = 2^24")
    println("No. Gaussian Pairs = " + to_string(gc))
    println("Sums = " + format_float(sx, 15) + " " + format_float(sy, 15))
    println("Counts: " + counts)
    if sx_err <= eps && sy_err <= eps {
        println("Verification = SUCCESSFUL")
    } else {
        println("Verification = UNSUCCESSFUL")
    }
    return 0
}

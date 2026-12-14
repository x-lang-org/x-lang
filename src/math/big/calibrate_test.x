// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// TestCalibrate determines appropriate thresholds for when to use
// different calculation algorithms. To run it, use:
//
//	go test -run=Calibrate -calibrate >cal.log
//
// Calibration data is printed in CSV format, along with the normal test output.
// See calibrate.md for more details about using the output.

// Translated from go1.27.5 src/math/big/calibrate_test.go
module big

import flag
import fmt
import internal.sysinfo
import math
import runtime
import slices
import strings
import sync
import testing
import time
import unsafe as _

let calibrate = flag::bool_val("calibrate", false, "run calibration test")

//go:linkname calibrate_once math/big.calibrateOnce
let mutable calibrate_once: sync::Once

//go:linkname test_calibrate math/big.TestCalibrate
export function test_calibrate(mutable t: &testing::T) {
    if not (*calibrate) {
        return
    }
    t.run("KaratsubaMul", compute_karatsuba_threshold)
    t.run("BasicSqr", compute_basic_sqr_threshold)
    t.run("KaratsubaSqr", compute_karatsuba_sqr_threshold)
    t.run("DivRecursive", compute_div_recursive_threshold)
}

//go:linkname compute_karatsuba_threshold math/big.computeKaratsubaThreshold
function compute_karatsuba_threshold(t: &testing::T) {
    let set = function(n: integer) {
        karatsuba_threshold = n
    }
    compute_threshold(t, "karatsuba", set, 0, 4, 200, bench_mul, 200, 8, 400)
}

//go:linkname bench_mul math/big.benchMul
function bench_mul(size: integer) -> () -> unit {
    let x = rnd_nat(size)
    let y = rnd_nat(size)
    let z: Nat = nil
    return function() {
        z.mul(nil, x, y)
    }
}

//go:linkname compute_basic_sqr_threshold math/big.computeBasicSqrThreshold
function compute_basic_sqr_threshold(t: &testing::T) {
    set_during_test(t, &karatsuba_sqr_threshold, 1e9)
    let set = function(n: integer) {
        basic_sqr_threshold = n
    }
    compute_threshold(t, "basicSqr", set, 2, 1, 40, bench_basic_sqr, 1, 1, 40)
}

//go:linkname bench_basic_sqr math/big.benchBasicSqr
function bench_basic_sqr(size: integer) -> () -> unit {
    let x = rnd_nat(size)
    let z: Nat = nil
    return function() {
        for _ in 0..<100 {
            z.sqr(nil, x)
        }
    }
}

//go:linkname compute_karatsuba_sqr_threshold math/big.computeKaratsubaSqrThreshold
function compute_karatsuba_sqr_threshold(t: &testing::T) {
    let set = function(n: integer) {
        karatsuba_sqr_threshold = n
    }
    compute_threshold(t, "karatsubaSqr", set, 0, 4, 200, bench_sqr, 200, 8, 400)
}

//go:linkname bench_sqr math/big.benchSqr
function bench_sqr(size: integer) -> () -> unit {
    let x = rnd_nat(size)
    let z: Nat = nil
    return function() {
        z.sqr(nil, x)
    }
}

//go:linkname compute_div_recursive_threshold math/big.computeDivRecursiveThreshold
function compute_div_recursive_threshold(t: &testing::T) {
    let set = function(n: integer) {
        div_recursive_threshold = n
    }
    compute_threshold(t, "divRecursive", set, 4, 4, 200, bench_div, 200, 8, 400)
}

//go:linkname bench_div math/big.benchDiv
function bench_div(size: integer) -> () -> unit {
    let divx = rnd_nat(2 * size)
    let divy = rnd_nat(size)
    let z: Nat = nil
    let r: Nat = nil
    return function() {
        z.div(nil, r, divx, divy)
    }
}

//go:linkname compute_threshold math/big.computeThreshold
function compute_threshold(t: &testing::T, name: string, set: (integer) -> unit, threshold_lo: integer, threshold_step: integer, threshold_hi: integer, bench: (integer) -> () -> unit, size_lo: integer, size_step: integer, size_hi: integer) {
    fmt::printf("-- calibrate-%s.csv --\n", name)
    defer fmt::printf("-- eof --\n")
    fmt::printf("goos,%s\n", runtime::GOOS)
    fmt::printf("goarch,%s\n", runtime::GOARCH)
    fmt::printf("cpu,%s\n", sysinfo::cpu_name())
    fmt::printf("calibrate,%s\n", name)
    let mutable sizes: [integer] = nil
    let mutable thresholds: [integer] = nil
    {
        let mutable size = size_lo
        while size <= size_hi {
            sizes = sizes.appending(size)
            size += size_step
        }
    }
    {
        let mutable thresh = threshold_lo
        while thresh <= threshold_hi {
            thresholds = thresholds.appending(thresh)
            thresh += threshold_step
        }
    }
    fmt::printf("%s\n", csv("size \\ threshold", thresholds))
    let mutable times = ([[float]])::with_length(sizes.length())
    for i in 0..<sizes.length() {
        times[i] = ([float])::with_length(thresholds.length())
        for j in 0..<thresholds.length() {
            times[i][j] = math::inf(+1)
        }
    }
    const MAX_ROUNDS = 1600
    const STABLE = 20
    const CONVERGED = 200
    for (i, size) in sizes {
        let b = bench(size)
        let mutable same = 0
        for _ in 0..<MAX_ROUNDS {
            let mutable better = false
            for (j, threshold) in thresholds {
                if false and threshold > size + 2 * size_step {
                    continue
                }
                if false and name == "basicSqr" and (threshold < size - 1 or threshold > size + 3) {
                    continue
                }
                set(threshold)
                b()
                b()
                let mutable tmin = times[i][j]
                {
                    let mutable k = 0
                    while k < STABLE {
                        let start = time::now()
                        b()
                        let t = time::since(start) as float
                        if t < tmin {
                            if t < tmin * 99 / 100 {
                                better = true
                                k = 0
                            }
                            tmin = t
                        }
                        k += 1
                    }
                }
                times[i][j] = tmin
            }
            if not better {
                {
                    same += 1
                    if same >= CONVERGED {
                        break
                    }
                }
            }
        }
        fmt::printf("%s\n", csv(fmt::sprint(size), times[i]))
    }
    fmt::printf("%s\n", csv("size \\ threshold", thresholds))
    let mutable norms = ([[float]])::with_length(sizes.length())
    for (i, times) in times {
        let m = min(1e100, slices::min(times))
        norms[i] = ([float])::with_length(times.length())
        for (j, d) in times {
            norms[i][j] = d / m
        }
        fmt::printf("%s\n", csv(fmt::sprint(sizes[i]), norms[i]))
    }
    let mutable geomeans = ([float])::with_length(thresholds.length())
    for j in 0..<thresholds.length() {
        let mutable p = 1.0
        let mutable n = 0
        for i in 0..<sizes.length() {
            {
                let v = norms[i][j]
                if not math::is_inf(v, +1) {
                    p *= v
                    n += 1
                }
            }
        }
        if n == 0 {
            geomeans[j] = math::inf(+1)
        } else {
            geomeans[j] = math::pow(p, 1 / (n as float))
        }
    }
    fmt::printf("%s\n", csv("geomean", geomeans))
    let mutable lo10: integer = 0
    let mutable lo5: integer = 0
    let mutable best: integer = 0
    let mutable hi5: integer = 0
    let mutable hi10: integer = 0
    for (i, g) in geomeans {
        if g < geomeans[best] {
            best = i
        }
    }
    lo5 = best
    while lo5 > 0 and geomeans[lo5 - 1] <= 1.05 {
        lo5 -= 1
    }
    lo10 = lo5
    while lo10 > 0 and geomeans[lo10 - 1] <= 1.10 {
        lo10 -= 1
    }
    hi5 = best
    while hi5 + 1 < geomeans.length() and geomeans[hi5 + 1] <= 1.05 {
        hi5 += 1
    }
    hi10 = hi5
    while hi10 + 1 < geomeans.length() and geomeans[hi10 + 1] <= 1.10 {
        hi10 += 1
    }
    fmt::printf("lo10%%,%d\n", thresholds[lo10])
    fmt::printf("lo5%%,%d\n", thresholds[lo5])
    fmt::printf("min,%d\n", thresholds[best])
    fmt::printf("hi5%%,%d\n", thresholds[hi5])
    fmt::printf("hi10%%,%d\n", thresholds[hi10])
    set(thresholds[best])
}

// csv returns a single csv line starting with name and followed by the values.
// Values that are float64 +infinity, denoting missing data, are replaced by an empty string.
function csv<T: integer | float>(name: string, values: [T]) -> string {
    let mutable line = [name]
    for v in values {
        if math::is_inf(v as float, +1) {
            line = line.appending("")
        } else {
            line = line.appending(fmt::sprint(v))
        }
    }
    return strings::join(line, ",")
}

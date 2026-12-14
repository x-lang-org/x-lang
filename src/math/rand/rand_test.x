// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/rand/rand_test.go
module rand_test

import bytes
import errors
import fmt
import internal.testenv
import io
import math
import math.rand as .
import os
import runtime
import strings
import sync
import testing
import testing.iotest

const NUM_TEST_SAMPLES = 10000

let mutable rn

let mutable kn

let mutable wn

let mutable fn

let mutable re

let mutable ke

let mutable we

let mutable fe

struct StatsResults {
    mean: float,
    stddev: float,
    close_enough: float,
    max_error: float,
}

function near_equal(a: float, b: float, close_enough: float, max_error: float) -> boolean {
    let abs_diff = math::abs(a - b)
    if abs_diff < close_enough {
        return true
    }
    return abs_diff / max(math::abs(a), math::abs(b)) < max_error
}

let test_seeds: [int64] = [1, 1754801282, 1698661970, 1550503961]

// StatsResults.check_similar_distribution returns success if the mean and stddev of the
// two statsResults are similar.
function (sr: &StatsResults).check_similar_distribution(expected: &StatsResults) -> Error {
    if not near_equal(sr.mean, expected.mean, expected.close_enough, expected.max_error) {
        let s = fmt::sprintf("mean %v != %v (allowed error %v, %v)", sr.mean, expected.mean, expected.close_enough, expected.max_error)
        fmt::println(s)
        return errors::new(s)
    }
    if not near_equal(sr.stddev, expected.stddev, expected.close_enough, expected.max_error) {
        let s = fmt::sprintf("stddev %v != %v (allowed error %v, %v)", sr.stddev, expected.stddev, expected.close_enough, expected.max_error)
        fmt::println(s)
        return errors::new(s)
    }
    return nil
}

function get_stats_results(samples: [float]) -> &StatsResults {
    let mutable res = &StatsResults {}
    let mutable sum: float = 0.0
    let mutable squaresum: float = 0.0
    for s in samples {
        sum += s
        squaresum += s * s
    }
    res.mean = sum / (samples.length() as float)
    res.stddev = math::sqrt(squaresum / (samples.length() as float) - res.mean * res.mean)
    return res
}

function check_sample_distribution(mutable t: &testing::T, samples: [float], expected: &StatsResults) {
    t.common.helper()
    let mutable actual = get_stats_results(samples)
    let err = actual.check_similar_distribution(expected)
    if err != nil {
        t.common.error(err)
    }
}

function check_sample_slice_distributions(mutable t: &testing::T, samples: [float], nslices: integer, expected: &StatsResults) {
    t.common.helper()
    let chunk = samples.length() / nslices
    {
        let mutable i = 0
        while i < nslices {
            let low = i * chunk
            let mutable high: integer = 0
            if i == nslices - 1 {
                high = samples.length() - 1
            } else {
                high = (i + 1) * chunk
            }
            check_sample_distribution(t, samples[low..<high], expected)
            i += 1
        }
    }
}

function generate_normal_samples(nsamples: integer, mean: float, stddev: float, seed: int64) -> [float] {
    let mutable r = new(new_source(seed))
    let mutable samples = ([float])::with_length(nsamples)
    for i in 0..<samples.length() {
        samples[i] = r.norm_float64() * stddev + mean
    }
    return samples
}

function test_normal_distribution(t: &testing::T, nsamples: integer, mean: float, stddev: float, seed: int64) {
    let samples = generate_normal_samples(nsamples, mean, stddev, seed)
    let error_scale = max(1.0, stddev)
    let expected = &StatsResults { mean: mean, stddev: stddev, close_enough: 0.10 * error_scale, max_error: 0.08 * error_scale }
    check_sample_distribution(t, samples, expected)
    check_sample_slice_distributions(t, samples, 2, expected)
    check_sample_slice_distributions(t, samples, 7, expected)
}

export function test_standard_normal_values(t: &testing::T) {
    for seed in test_seeds {
        test_normal_distribution(t, NUM_TEST_SAMPLES, 0, 1, seed)
    }
}

export function test_non_standard_normal_values(t: &testing::T) {
    let mutable sdmax = 1000.0
    let mutable mmax = 1000.0
    if testing::short() {
        sdmax = 5
        mmax = 5
    }
    {
        let mutable sd = 0.5
        while sd < sdmax {
            {
                let mutable m = 0.5
                while m < mmax {
                    for seed in test_seeds {
                        test_normal_distribution(t, NUM_TEST_SAMPLES, m, sd, seed)
                        if testing::short() {
                            break
                        }
                    }
                    m *= 2
                }
            }
            sd *= 2
        }
    }
}

function generate_exponential_samples(nsamples: integer, rate: float, seed: int64) -> [float] {
    let mutable r = new(new_source(seed))
    let mutable samples = ([float])::with_length(nsamples)
    for i in 0..<samples.length() {
        samples[i] = r.exp_float64() / rate
    }
    return samples
}

function test_exponential_distribution(t: &testing::T, nsamples: integer, rate: float, seed: int64) {
    let mean = 1 / rate
    let stddev = mean
    let samples = generate_exponential_samples(nsamples, rate, seed)
    let error_scale = max(1.0, 1 / rate)
    let expected = &StatsResults { mean: mean, stddev: stddev, close_enough: 0.10 * error_scale, max_error: 0.20 * error_scale }
    check_sample_distribution(t, samples, expected)
    check_sample_slice_distributions(t, samples, 2, expected)
    check_sample_slice_distributions(t, samples, 7, expected)
}

export function test_standard_exponential_values(t: &testing::T) {
    for seed in test_seeds {
        test_exponential_distribution(t, NUM_TEST_SAMPLES, 1, seed)
    }
}

export function test_non_standard_exponential_values(t: &testing::T) {
    {
        let mutable rate = 0.05
        while rate < 10 {
            for seed in test_seeds {
                test_exponential_distribution(t, NUM_TEST_SAMPLES, rate, seed)
                if testing::short() {
                    break
                }
            }
            rate *= 2
        }
    }
}

function init_norm() -> ([uint32], [float32], [float32]) {
    let mutable test_kn: [uint32] = nil
    let mutable test_wn: [float32] = nil
    let mutable test_fn: [float32] = nil
    const M1 = 1 << 31
    let mutable dn: float = rn
    let mutable tn = dn
    let vn: float = 9.91256303526217e-3
    test_kn = ([uint32])::with_length(128)
    test_wn = ([float32])::with_length(128)
    test_fn = ([float32])::with_length(128)
    let q = vn / math::exp(-0.5 * dn * dn)
    test_kn[0] = (dn / q * M1) as uint32
    test_kn[1] = 0
    test_wn[0] = (q / M1) as float32
    test_wn[127] = (dn / M1) as float32
    test_fn[0] = 1.0
    test_fn[127] = math::exp(-0.5 * dn * dn) as float32
    {
        let mutable i = 126
        while i >= 1 {
            dn = math::sqrt(-2.0 * math::log(vn / dn + math::exp(-0.5 * dn * dn)))
            test_kn[i + 1] = (dn / tn * M1) as uint32
            tn = dn
            test_fn[i] = math::exp(-0.5 * dn * dn) as float32
            test_wn[i] = (dn / M1) as float32
            i -= 1
        }
    }
    return (test_kn, test_wn, test_fn)
}

function init_exp() -> ([uint32], [float32], [float32]) {
    let mutable test_ke: [uint32] = nil
    let mutable test_we: [float32] = nil
    let mutable test_fe: [float32] = nil
    const M2 = 1 << 32
    let mutable de: float = re
    let mutable te = de
    let ve: float = 3.9496598225815571993e-3
    test_ke = ([uint32])::with_length(256)
    test_we = ([float32])::with_length(256)
    test_fe = ([float32])::with_length(256)
    let q = ve / math::exp(-de)
    test_ke[0] = (de / q * M2) as uint32
    test_ke[1] = 0
    test_we[0] = (q / M2) as float32
    test_we[255] = (de / M2) as float32
    test_fe[0] = 1.0
    test_fe[255] = math::exp(-de) as float32
    {
        let mutable i = 254
        while i >= 1 {
            de = -math::log(ve / de + math::exp(-de))
            test_ke[i + 1] = (de / te * M2) as uint32
            te = de
            test_fe[i] = math::exp(-de) as float32
            test_we[i] = (de / M2) as float32
            i -= 1
        }
    }
    return (test_ke, test_we, test_fe)
}

// compare_uint32_slices returns the first index where the two slices
// disagree, or <0 if the lengths are the same and all elements
// are identical.
function compare_uint32_slices(s1: [uint32], s2: [uint32]) -> integer {
    if s1.length() != s2.length() {
        if s1.length() > s2.length() {
            return s2.length() + 1
        }
        return s1.length() + 1
    }
    for i in 0..<s1.length() {
        if s1[i] != s2[i] {
            return i
        }
    }
    return -1
}

// compare_float32_slices returns the first index where the two slices
// disagree, or <0 if the lengths are the same and all elements
// are identical.
function compare_float32_slices(s1: [float32], s2: [float32]) -> integer {
    if s1.length() != s2.length() {
        if s1.length() > s2.length() {
            return s2.length() + 1
        }
        return s1.length() + 1
    }
    for i in 0..<s1.length() {
        if not near_equal(s1[i] as float, s2[i] as float, 0, 1e-7) {
            return i
        }
    }
    return -1
}

export function test_norm_tables(mutable t: &testing::T) {
    let (test_kn, test_wn, test_fn) = init_norm()
    {
        let i = compare_uint32_slices(kn[0..], test_kn)
        if i >= 0 {
            t.common.errorf("kn disagrees at index %v; %v != %v", i, kn[i], test_kn[i])
        }
    }
    {
        let i = compare_float32_slices(wn[0..], test_wn)
        if i >= 0 {
            t.common.errorf("wn disagrees at index %v; %v != %v", i, wn[i], test_wn[i])
        }
    }
    {
        let i = compare_float32_slices(fn[0..], test_fn)
        if i >= 0 {
            t.common.errorf("fn disagrees at index %v; %v != %v", i, fn[i], test_fn[i])
        }
    }
}

export function test_exp_tables(mutable t: &testing::T) {
    let (test_ke, test_we, test_fe) = init_exp()
    {
        let i = compare_uint32_slices(ke[0..], test_ke)
        if i >= 0 {
            t.common.errorf("ke disagrees at index %v; %v != %v", i, ke[i], test_ke[i])
        }
    }
    {
        let i = compare_float32_slices(we[0..], test_we)
        if i >= 0 {
            t.common.errorf("we disagrees at index %v; %v != %v", i, we[i], test_we[i])
        }
    }
    {
        let i = compare_float32_slices(fe[0..], test_fe)
        if i >= 0 {
            t.common.errorf("fe disagrees at index %v; %v != %v", i, fe[i], test_fe[i])
        }
    }
}

function has_slow_floating_point() -> boolean {
    when runtime::GOARCH is {
        "arm" => {
            return os::getenv("GOARM") == "5" or strings::has_suffix(os::getenv("GOARM"), ",softfloat")
        }
        "mips" | "mipsle" | "mips64" | "mips64le" => {
            return true
        }
    }
    return false
}

export function test_float32(mutable t: &testing::T) {
    let mutable num = 10e6 as integer
    if testing::short() and (testenv::builder() == "" or has_slow_floating_point()) {
        num /= 100
    }
    let mutable r = new(new_source(1))
    {
        let mutable ct = 0
        while ct < num {
            let f = r.float32()
            if f >= 1 {
                t.common.fatal("Float32() should be in range [0,1). ct:", ct, "f:", f)
            }
            ct += 1
        }
    }
}

function test_read_uniformity_inner(mutable t: &testing::T, n: integer, seed: int64) {
    let mutable r = new(new_source(seed))
    let buf = ([byte])::with_length(n)
    let (n_read, err) = r.read(buf)
    if err != nil {
        t.common.errorf("Read err %v", err)
    }
    if n_read != n {
        t.common.errorf("Read returned unexpected n; %d != %d", n_read, n)
    }
    let mean = 255.0 / 2
    let stddev = 256.0 / math::sqrt(12.0)
    let error_scale = stddev / math::sqrt(n as float)
    let expected = &StatsResults { mean: mean, stddev: stddev, close_enough: 0.10 * error_scale, max_error: 0.08 * error_scale }
    let mutable samples = ([float])::with_length(n)
    for (i, val) in buf {
        samples[i] = val as float
    }
    check_sample_distribution(t, samples, expected)
}

export function test_read_uniformity(t: &testing::T) {
    let test_buffer_sizes = [2, 4, 7, 64, 1024, 1 << 16, 1 << 20]
    for seed in test_seeds {
        for n in test_buffer_sizes {
            test_read_uniformity_inner(t, n, seed)
        }
    }
}

export function test_read_empty(mutable t: &testing::T) {
    let mutable r = new(new_source(1))
    let buf = ([byte])::with_length(0)
    let (n, err) = r.read(buf)
    if err != nil {
        t.common.errorf("Read err into empty buffer; %v", err)
    }
    if n != 0 {
        t.common.errorf("Read into empty buffer returned unexpected n of %d", n)
    }
}

export function test_read_by_one_byte(mutable t: &testing::T) {
    let mutable r = new(new_source(1))
    let b1 = ([byte])::with_length(100)
    let (_, mutable err) = io::read_full(iotest::one_byte_reader(r), b1)
    if err != nil {
        t.common.errorf("read by one byte: %v", err)
    }
    r = new(new_source(1))
    let b2 = ([byte])::with_length(100)
    (_, err) = r.read(b2)
    if err != nil {
        t.common.errorf("read: %v", err)
    }
    if not bytes::equal(b1, b2) {
        t.common.errorf("read by one byte vs single read:\n%x\n%x", b1, b2)
    }
}

export function test_read_seed_reset(mutable t: &testing::T) {
    let mutable r = new(new_source(42))
    let b1 = ([byte])::with_length(128)
    let (_, mutable err) = r.read(b1)
    if err != nil {
        t.common.errorf("read: %v", err)
    }
    r.seed(42)
    let b2 = ([byte])::with_length(128)
    (_, err) = r.read(b2)
    if err != nil {
        t.common.errorf("read: %v", err)
    }
    if not bytes::equal(b1, b2) {
        t.common.errorf("mismatch after re-seed:\n%x\n%x", b1, b2)
    }
}

export function test_shuffle_small(mutable t: &testing::T) {
    let mutable r = new(new_source(1))
    {
        let mutable n = 0
        while n <= 1 {
            r.shuffle(n, function(i: integer, j: integer) {
                t.common.fatalf("swap called, n=%d i=%d j=%d", n, i, j)
            })
            n += 1
        }
    }
}

// encode_perm converts from a permuted slice of length n, such as Perm generates, to an int in [0, n!).
// See https://en.wikipedia.org/wiki/Lehmer_code.
// encodePerm modifies the input slice.
function encode_perm(s: [integer]) -> integer {
    for (i, x) in s {
        let mutable r = s[i + 1..]
        for (j, y) in r {
            if y > x {
                r[j] -= 1
            }
        }
    }
    let mutable m = 0
    let mutable fact = 1
    {
        let mutable i = s.length() - 1
        while i >= 0 {
            m += s[i] * fact
            fact *= s.length() - i
            i -= 1
        }
    }
    return m
}

// test_uniform_factorial tests several ways of generating a uniform value in [0, n!).
export function test_uniform_factorial(mutable t: &testing::T) {
    let mutable r = new(new_source(test_seeds[0]))
    let mutable top = 6
    if testing::short() {
        top = 3
    }
    {
        let mutable n = 3
        while n <= top {
            t.run(fmt::sprintf("n=%d", n), function(mutable t: &testing::T) {
                let mutable nfact = 1
                {
                    let mutable i = 2
                    while i <= n {
                        nfact *= i
                        i += 1
                    }
                }
                let mutable p = ([integer])::with_length(n)
                let tests: [struct { name: string, fn: () -> integer }; 4] = [struct { name: string, fn: () -> integer } { name: "Int31n", fn: function() -> integer {
                    return r.int31n(nfact as int32) as integer
                } }, struct { name: string, fn: () -> integer } { name: "int31n", fn: function() -> integer {
                    return int31n_for_test(r, nfact as int32) as integer
                } }, struct { name: string, fn: () -> integer } { name: "Perm", fn: function() -> integer {
                    return encode_perm(r.perm(n))
                } }, struct { name: string, fn: () -> integer } { name: "Shuffle", fn: function() -> integer {
                    for i in 0..<p.length() {
                        p[i] = i
                    }
                    r.shuffle(n, function(i: integer, j: integer) {
                        (p[i], p[j]) = (p[j], p[i])
                    })
                    return encode_perm(p)
                } }]
                for test in tests {
                    t.run(test.name, function(t: &testing::T) {
                        let mutable nsamples = 10 * nfact
                        if nsamples < 200 {
                            nsamples = 200
                        }
                        let mutable samples = ([float])::with_length(nsamples)
                        for i in 0..<samples.length() {
                            // Generate some uniformly distributed values and count their occurrences.
                            const ITERS = 1000
                            let mutable counts = ([integer])::with_length(nfact)
                            {
                                let mutable i = 0
                                while i < ITERS {
                                    counts[test.fn()] += 1
                                    i += 1
                                }
                            }
                            let want = ITERS / (nfact as float)
                            let mutable χ2: float = 0.0
                            for have in counts {
                                let err = (have as float) - want
                                χ2 += err * err
                            }
                            χ2 /= want
                            samples[i] = χ2
                        }
                        let dof = (nfact - 1) as float
                        let mutable expected = &StatsResults { mean: dof, stddev: math::sqrt(2 * dof) }
                        let error_scale = max(1.0, expected.stddev)
                        expected.close_enough = 0.10 * error_scale
                        expected.max_error = 0.08
                        check_sample_distribution(t, samples, expected)
                    })
                }
            })
            n += 1
        }
    }
}

export function test_seed_nop(mutable t: &testing::T) {
    t.run("randseednop=0", function(mutable t: &testing::T) {
        t.setenv("GODEBUG", "randseednop=0")
        seed(1)
        let before = int63()
        seed(1)
        let after = int63()
        if before != after {
            t.common.fatal("global Seed should take effect")
        }
    })
    t.run("randseednop=1", function(mutable t: &testing::T) {
        t.setenv("GODEBUG", "randseednop=1")
        seed(1)
        let before = int63()
        seed(1)
        let after = int63()
        if before == after {
            t.common.fatal("global Seed should be a no-op")
        }
    })
    t.run("GODEBUG unset", function(mutable t: &testing::T) {
        seed(1)
        let before = int63()
        seed(1)
        let after = int63()
        if before == after {
            t.common.fatal("global Seed should default to being a no-op")
        }
    })
}

export function benchmark_int63_threadsafe(b: &testing::B) {
    {
        let mutable n = b.n
        while n > 0 {
            int63()
            n -= 1
        }
    }
}

export function benchmark_int63_threadsafe_parallel(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            int63()
        }
    })
}

export function benchmark_int63_unthreadsafe(b: &testing::B) {
    let mutable r = new(new_source(1))
    {
        let mutable n = b.n
        while n > 0 {
            r.int63()
            n -= 1
        }
    }
}

export function benchmark_intn1000(b: &testing::B) {
    let mutable r = new(new_source(1))
    {
        let mutable n = b.n
        while n > 0 {
            r.intn(1000)
            n -= 1
        }
    }
}

export function benchmark_int63n1000(b: &testing::B) {
    let mutable r = new(new_source(1))
    {
        let mutable n = b.n
        while n > 0 {
            r.int63n(1000)
            n -= 1
        }
    }
}

export function benchmark_int31n1000(b: &testing::B) {
    let mutable r = new(new_source(1))
    {
        let mutable n = b.n
        while n > 0 {
            r.int31n(1000)
            n -= 1
        }
    }
}

export function benchmark_float32(b: &testing::B) {
    let mutable r = new(new_source(1))
    {
        let mutable n = b.n
        while n > 0 {
            r.float32()
            n -= 1
        }
    }
}

export function benchmark_float64(b: &testing::B) {
    let mutable r = new(new_source(1))
    {
        let mutable n = b.n
        while n > 0 {
            r.float64()
            n -= 1
        }
    }
}

export function benchmark_perm3(b: &testing::B) {
    let mutable r = new(new_source(1))
    {
        let mutable n = b.n
        while n > 0 {
            r.perm(3)
            n -= 1
        }
    }
}

export function benchmark_perm30(b: &testing::B) {
    let mutable r = new(new_source(1))
    {
        let mutable n = b.n
        while n > 0 {
            r.perm(30)
            n -= 1
        }
    }
}

export function benchmark_perm30_via_shuffle(b: &testing::B) {
    let mutable r = new(new_source(1))
    {
        let mutable n = b.n
        while n > 0 {
            let mutable p = ([integer])::with_length(30)
            for i in 0..<p.length() {
                p[i] = i
            }
            r.shuffle(30, function(i: integer, j: integer) {
                (p[i], p[j]) = (p[j], p[i])
            })
            n -= 1
        }
    }
}

// benchmark_shuffle_overhead uses a minimal swap function
// to measure just the shuffling overhead.
export function benchmark_shuffle_overhead(mutable b: &testing::B) {
    let mutable r = new(new_source(1))
    {
        let mutable n = b.n
        while n > 0 {
            r.shuffle(52, function(i: integer, j: integer) {
                if i < 0 or i >= 52 or j < 0 or j >= 52 {
                    b.common.fatalf("bad swap(%d, %d)", i, j)
                }
            })
            n -= 1
        }
    }
}

export function benchmark_read3(mutable b: &testing::B) {
    let mutable r = new(new_source(1))
    let buf = ([byte])::with_length(3)
    b.reset_timer()
    {
        let mutable n = b.n
        while n > 0 {
            r.read(buf)
            n -= 1
        }
    }
}

export function benchmark_read64(mutable b: &testing::B) {
    let mutable r = new(new_source(1))
    let buf = ([byte])::with_length(64)
    b.reset_timer()
    {
        let mutable n = b.n
        while n > 0 {
            r.read(buf)
            n -= 1
        }
    }
}

export function benchmark_read1000(mutable b: &testing::B) {
    let mutable r = new(new_source(1))
    let buf = ([byte])::with_length(1000)
    b.reset_timer()
    {
        let mutable n = b.n
        while n > 0 {
            r.read(buf)
            n -= 1
        }
    }
}

export function benchmark_concurrent(b: &testing::B) {
    const GOROUTINES = 4
    let mutable wg = sync::WaitGroup {}
    wg.add(GOROUTINES)
    {
        let mutable i = 0
        while i < GOROUTINES {
            concurrently { function() {
                defer wg.done()
                {
                    let mutable n = b.n
                    while n > 0 {
                        int63()
                        n -= 1
                    }
                }
            }() }
            i += 1
        }
    }
    wg.wait()
}

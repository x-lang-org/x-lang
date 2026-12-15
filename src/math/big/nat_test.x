// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/math/big/nat_test.x
module big

import fmt
import math
import math.bits
import math.rand.v2 as rand
import runtime
import strings
import testing
import unsafe as _

//x:linkname cmp_tests math/big.cmpTests
let cmp_tests: [struct { x: Nat, y: Nat, r: integer }] = [
    struct { x: Nat, y: Nat, r: integer } { x: nil, y: nil, r: 0 },
    struct { x: Nat, y: Nat, r: integer } { x: nil, y: nil as Nat, r: 0 },
    struct { x: Nat, y: Nat, r: integer } { x: nil as Nat, y: nil, r: 0 },
    struct { x: Nat, y: Nat, r: integer } { x: nil as Nat, y: nil as Nat, r: 0 },
    struct { x: Nat, y: Nat, r: integer } { x: Nat { 0 }, y: Nat { 0 }, r: 0 },
    struct { x: Nat, y: Nat, r: integer } { x: Nat { 0 }, y: Nat { 1 }, r: -1 },
    struct { x: Nat, y: Nat, r: integer } { x: Nat { 1 }, y: Nat { 0 }, r: 1 },
    struct { x: Nat, y: Nat, r: integer } { x: Nat { 1 }, y: Nat { 1 }, r: 0 },
    struct { x: Nat, y: Nat, r: integer } { x: Nat { 0, M }, y: Nat { 1 }, r: 1 },
    struct { x: Nat, y: Nat, r: integer } { x: Nat { 1 }, y: Nat { 0, M }, r: -1 },
    struct { x: Nat, y: Nat, r: integer } { x: Nat { 1, M }, y: Nat { 0, M }, r: 1 },
    struct { x: Nat, y: Nat, r: integer } { x: Nat { 0, M }, y: Nat { 1, M }, r: -1 },
    struct { x: Nat, y: Nat, r: integer } { x: Nat { 16, 571956, 8794, 68 }, y: Nat { 837, 9146, 1, 754489 }, r: -1 },
    struct { x: Nat, y: Nat, r: integer } { x: Nat { 34986, 41, 105, 1957 }, y: Nat { 56, 7458, 104, 1957 }, r: 1 }
]

//x:linkname test_cmp math/big.TestCmp
export function test_cmp(mutable t: &testing::T) {
    for (i, a) in cmp_tests {
        let r = a.x.cmp(a.y)
        if r != a.r {
            t.errorf("#%d got r = %v; want %v", i, r, a.r)
        }
    }
}

type FunNN = (Nat, Nat, Nat) -> Nat

type FunSNN = (Nat, &Stack, Nat, Nat) -> Nat

struct ArgNN {
    z: Nat,
    x: Nat,
    y: Nat,
}

//x:linkname sum_nn math/big.sumNN
let sum_nn: [ArgNN] = [
    ArgNN {}, ArgNN { z: Nat { 1 }, x: nil, y: Nat { 1 } },
    ArgNN { z: Nat { 1111111110 }, x: Nat { 123456789 }, y: Nat { 987654321 } },
    ArgNN { z: Nat { 0, 0, 0, 1 }, x: nil, y: Nat { 0, 0, 0, 1 } },
    ArgNN { z: Nat { 0, 0, 0, 1111111110 }, x: Nat { 0, 0, 0, 123456789 }, y: Nat { 0, 0, 0, 987654321 } },
    ArgNN { z: Nat { 0, 0, 0, 1 }, x: Nat { 0, 0, M }, y: Nat { 0, 0, 1 } }
]

//x:linkname prod_nn math/big.prodNN
let prod_nn = prod_tests().extend(prod_nn_extra)

function permute<E>(x: [E]) {
    let mutable out = ([E])::with_length(x.length())
    for (i, j) in rand::perm(x.length()) {
        out[i] = x[j]
    }
    x.copy_from(out)
}

//x:linkname test_mul_inner math/big.testMul
// test_mul_inner returns the product of x and y using the grade-school algorithm,
// as a reference implementation.
function test_mul_inner(x: Nat, y: Nat) -> Nat {
    let mutable z = Nat::with_length(x.length() + y.length())
    for (i, xi) in x {
        for (j, yj) in y {
            let (mutable hi, lo) = bits::mul(xi as uint, yj as uint)
            let mutable k = i + j
            let (mutable s, mutable c) = bits::add(z[k] as uint, lo, 0)
            z[k] = s as Word
            k += 1
            while hi != 0 or c != 0 {
                (s, c) = bits::add(z[k] as uint, hi, c)
                hi = 0
                z[k] = s as Word
                k += 1
            }
        }
    }
    return z.norm()
}

//x:linkname prod_tests math/big.prodTests
function prod_tests() -> [ArgNN] {
    let mutable tests: [ArgNN] = nil
    for size in 0..<10 {
        let mutable x: Nat = nil
        let mutable y: Nat = nil
        for i in 0..<size {
            x = x.appending((i + 1) as Word)
            y = y.appending((i + 1 + size) as Word)
        }
        permute(x)
        permute(y)
        x = x.norm()
        y = y.norm()
        tests = tests.appending(ArgNN { z: test_mul_inner(x, y), x: x, y: y })
    }
    let words: [Word] = [0, 1, 2, 3, 4, ~(0 as Word), ~(1 as Word), ~(2 as Word), ~(3 as Word)]
    for size in 0..<10 {
        if size == 0 {
            continue
        }
        for _ in 0..<10 {
            let mutable x = Nat::with_length(size)
            let mutable y = Nat::with_length(size)
            for i in 0..<size {
                x[i] = words[rand::n(words.length())]
                y[i] = words[rand::n(words.length())]
            }
            x = x.norm()
            y = y.norm()
            tests = tests.appending(ArgNN { z: test_mul_inner(x, y), x: x, y: y })
        }
    }
    return tests
}

//x:linkname prod_nn_extra math/big.prodNNExtra
let prod_nn_extra: [ArgNN] = [
    ArgNN { z: nil, x: Nat { 991 }, y: nil },
    ArgNN { z: Nat { 991 }, x: Nat { 991 }, y: Nat { 1 } },
    ArgNN { z: Nat { 991 * 991 }, x: Nat { 991 }, y: Nat { 991 } },
    ArgNN { z: Nat { 8, 22, 15 }, x: Nat { 2, 3 }, y: Nat { 4, 5 } },
    ArgNN { z: Nat { 10, 27, 52, 45, 28 }, x: Nat { 2, 3, 4 }, y: Nat { 5, 6, 7 } },
    ArgNN { z: Nat { 12, 32, 61, 100, 94, 76, 45 }, x: Nat { 2, 3, 4, 5 }, y: Nat { 6, 7, 8, 9 } },
    ArgNN { z: Nat { 12, 32, 61, 100, 94, 76, 45 }, x: Nat { 2, 3, 4, 5 }, y: Nat { 6, 7, 8, 9 } },
    ArgNN { z: Nat { 14, 37, 70, 114, 170, 166, 148, 115, 66 }, x: Nat { 2, 3, 4, 5, 6 }, y: Nat { 7, 8, 9, 10, 11 } },
    ArgNN { z: Nat { 991 * 991, 991 * 2, 1 }, x: Nat { 991, 1 }, y: Nat { 991, 1 } },
    ArgNN { z: Nat { 991 * 991, 991 * 777 * 2, 777 * 777 }, x: Nat { 991, 777 }, y: Nat { 991, 777 } },
    ArgNN { z: Nat { 0, 0, 991 * 991 }, x: Nat { 0, 991 }, y: Nat { 0, 991 } },
    ArgNN { z: Nat { 1 * 991, 2 * 991, 3 * 991, 4 * 991 }, x: Nat { 1, 2, 3, 4 }, y: Nat { 991 } },
    ArgNN { z: Nat { 4, 11, 20, 30, 20, 11, 4 }, x: Nat { 1, 2, 3, 4 }, y: Nat { 4, 3, 2, 1 } },
    ArgNN { z: nat_from_string("11790184577738583171520872861412518665678211592275841109096961"), x: nat_from_string("515377520732011331036461129765621272702107522001"), y: nat_from_string("22876792454961") },
    ArgNN { z: nat_from_string(strings::repeat("1", 70000)), x: nat_from_string("1" + strings::repeat(strings::repeat("0", 699) + "1", 99)), y: nat_from_string(strings::repeat("1", 700)) },
    ArgNN { z: nat_from_string(strings::repeat("1", 20000)), x: nat_from_string("1" + strings::repeat("0", 9999) + "1"), y: nat_from_string(strings::repeat("1", 10000)) }
]

//x:linkname nat_from_string math/big.natFromString
function nat_from_string(s: string) -> Nat {
    let (x, _, _, err) = (nil as Nat).scan_inner(strings::new_reader(s), 0, false)
    if err != nil {
        panic(err)
    }
    return x
}

//x:linkname test_set math/big.TestSet
export function test_set(mutable t: &testing::T) {
    for a in sum_nn {
        let z = (nil as Nat).set(a.z)
        if z.cmp(a.z) != 0 {
            t.errorf("got z = %v; want %v", z, a.z)
        }
    }
}

//x:linkname test_fun_nn math/big.testFunNN
function test_fun_nn(mutable t: &testing::T, msg: string, f: FunNN, a: ArgNN) {
    let z = f(nil, a.x, a.y)
    if z.cmp(a.z) != 0 {
        t.errorf("%s%+v\n\tgot z = %v; want %v", msg, a, z, a.z)
    }
}

//x:linkname test_fun_snn math/big.testFunSNN
function test_fun_snn(mutable t: &testing::T, msg: string, f: FunSNN, a: ArgNN) {
    t.helper()
    let mutable stk = get_stack()
    defer stk.free()
    let z = f(nil, stk, a.x, a.y)
    if z.cmp(a.z) != 0 {
        t.fatalf("%s%+v\n\tgot z = %v; want %v", msg, a, z, a.z)
    }
}

function set_during_test<V>(mutable t: &testing::T, mutable p: &V, v: V) {
    let old = *p
    *p = v
    t.cleanup(function() {
        *p = old
    })
}

//x:linkname test_add math/big.TestAdd
export function test_add(t: &testing::T) {
    for a in sum_nn {
        test_fun_nn(t, "add", Nat::add, a)
        (a.x, a.y) = (a.y, a.x)
        test_fun_nn(t, "add", Nat::add, a)
    }
}

//x:linkname test_sub math/big.TestSub
export function test_sub(t: &testing::T) {
    for a in sum_nn {
        (a.x, a.z) = (a.z, a.x)
        test_fun_nn(t, "sub", Nat::sub, a)
        (a.y, a.z) = (a.z, a.y)
        test_fun_nn(t, "sub", Nat::sub, a)
    }
}

//x:linkname test_nat_mul math/big.TestNatMul
export function test_nat_mul(mutable t: &testing::T) {
    t.run("Basic", function(t: &testing::T) {
        set_during_test(t, &karatsuba_threshold, 1e9)
        for a in prod_nn {
            if a.z.length() >= 100 {
                continue
            }
            test_fun_snn(t, "mul", Nat::mul_inner, a)
            (a.x, a.y) = (a.y, a.x)
            test_fun_snn(t, "mul", Nat::mul_inner, a)
        }
    })
    t.run("Karatsuba", function(t: &testing::T) {
        set_during_test(t, &karatsuba_threshold, 2)
        for a in prod_nn {
            test_fun_snn(t, "mul", Nat::mul_inner, a)
            (a.x, a.y) = (a.y, a.x)
            test_fun_snn(t, "mul", Nat::mul_inner, a)
        }
    })
    t.run("Mul", function(t: &testing::T) {
        for a in prod_nn {
            test_fun_snn(t, "mul", Nat::mul_inner, a)
            (a.x, a.y) = (a.y, a.x)
            test_fun_snn(t, "mul", Nat::mul_inner, a)
        }
    })
}

//x:linkname test_sqr math/big.testSqr
function test_sqr(mutable t: &testing::T, x: Nat) {
    let mutable stk = get_stack()
    defer stk.free()
    let mutable got = Nat::with_length(2 * x.length())
    let mutable want = Nat::with_length(2 * x.length())
    got = got.sqr(stk, x)
    want = want.mul_inner(stk, x, x)
    if got.cmp(want) != 0 {
        t.errorf("basicSqr(%v), got %v, want %v", x, got, want)
    }
}

//x:linkname test_nat_sqr math/big.TestNatSqr
export function test_nat_sqr(mutable t: &testing::T) {
    t.run("Basic", function(t: &testing::T) {
        set_during_test(t, &basic_sqr_threshold, 0)
        set_during_test(t, &karatsuba_sqr_threshold, 1e9)
        for a in prod_nn {
            if a.z.length() >= 100 {
                continue
            }
            test_sqr(t, a.x)
            test_sqr(t, a.y)
            test_sqr(t, a.z)
        }
    })
    t.run("Karatsuba", function(t: &testing::T) {
        set_during_test(t, &basic_sqr_threshold, 2)
        set_during_test(t, &karatsuba_sqr_threshold, 2)
        for a in prod_nn {
            test_sqr(t, a.x)
            test_sqr(t, a.y)
            test_sqr(t, a.z)
        }
    })
    t.run("Sqr", function(t: &testing::T) {
        for a in prod_nn {
            test_sqr(t, a.x)
            test_sqr(t, a.y)
            test_sqr(t, a.z)
        }
    })
}

//x:linkname mul_ranges_n math/big.mulRangesN
let mul_ranges_n: [struct { a: uint64, b: uint64, prod: string }] = [
    struct { a: uint64, b: uint64, prod: string } { a: 0, b: 0, prod: "0" },
    struct { a: uint64, b: uint64, prod: string } { a: 1, b: 1, prod: "1" },
    struct { a: uint64, b: uint64, prod: string } { a: 1, b: 2, prod: "2" },
    struct { a: uint64, b: uint64, prod: string } { a: 1, b: 3, prod: "6" },
    struct { a: uint64, b: uint64, prod: string } { a: 10, b: 10, prod: "10" },
    struct { a: uint64, b: uint64, prod: string } { a: 0, b: 100, prod: "0" },
    struct { a: uint64, b: uint64, prod: string } { a: 0, b: 1e9, prod: "0" },
    struct { a: uint64, b: uint64, prod: string } { a: 1, b: 0, prod: "1" },
    struct { a: uint64, b: uint64, prod: string } { a: 100, b: 1, prod: "1" },
    struct { a: uint64, b: uint64, prod: string } { a: 1, b: 10, prod: "3628800" },
    struct { a: uint64, b: uint64, prod: string } { a: 1, b: 20, prod: "2432902008176640000" },
    struct { a: uint64, b: uint64, prod: string } { a: 1, b: 100, prod: "933262154439441526816992388562667004907159682643816214685929" + "638952175999932299156089414639761565182862536979208272237582" + "51185210916864000000000000000000000000" },
    struct { a: uint64, b: uint64, prod: string } { a: math::MAX_UINT64 - 0, b: math::MAX_UINT64, prod: "18446744073709551615" },
    struct { a: uint64, b: uint64, prod: string } { a: math::MAX_UINT64 - 1, b: math::MAX_UINT64, prod: "340282366920938463408034375210639556610" },
    struct { a: uint64, b: uint64, prod: string } { a: math::MAX_UINT64 - 2, b: math::MAX_UINT64, prod: "6277101735386680761794095221682035635525021984684230311930" },
    struct { a: uint64, b: uint64, prod: string } { a: math::MAX_UINT64 - 3, b: math::MAX_UINT64, prod: "115792089237316195360799967654821100226821973275796746098729803619699194331160" }
]

//x:linkname test_mul_range_n math/big.TestMulRangeN
export function test_mul_range_n(mutable t: &testing::T) {
    let mutable stk = get_stack()
    defer stk.free()
    for (i, r) in mul_ranges_n {
        let prod = (nil as Nat).mul_range(stk, r.a, r.b).utoa(10) as string
        if prod != r.prod {
            t.errorf("#%d: got %s; want %s", i, prod, r.prod)
        }
    }
}

//x:linkname alloc_bytes math/big.allocBytes
// alloc_bytes returns the number of bytes allocated by invoking f.
function alloc_bytes(f: () -> unit) -> uint64 {
    let mutable stats = runtime::MemStats {}
    runtime::read_mem_stats(&stats)
    let t = stats.total_alloc
    f()
    runtime::read_mem_stats(&stats)
    return stats.total_alloc - t
}

//x:linkname test_mul_unbalanced math/big.TestMulUnbalanced
// test_mul_unbalanced tests that multiplying numbers of different lengths
// does not cause deep recursion and in turn allocate too much memory.
// Test case for issue 3807.
export function test_mul_unbalanced(mutable t: &testing::T) {
    let mutable stk = get_stack()
    defer stk.free()
    defer runtime::gomaxprocs(runtime::gomaxprocs(1))
    let x = rnd_nat(50000)
    let y = rnd_nat(40)
    let alloc_size = alloc_bytes(function() {
        (nil as Nat).mul_inner(stk, x, y)
    })
    let input_size = ((x.length() + y.length()) as uint64) * S
    {
        let ratio = alloc_size / (input_size as uint64)
        if ratio > 10 {
            t.errorf("multiplication uses too much memory (%d > %d times the size of inputs)", alloc_size, ratio)
        }
    }
}

//x:linkname rnd_nat math/big.rndNat
// rnd_nat returns a random nat value >= 0 of (usually) n words in length.
// In extremely unlikely cases it may be smaller than n words if the top-
// most words are 0.
function rnd_nat(n: integer) -> Nat {
    return (rnd_v(n) as Nat).norm()
}

//x:linkname rnd_nat1 math/big.rndNat1
// rnd_nat1 is like rndNat but the result is guaranteed to be > 0.
function rnd_nat1(n: integer) -> Nat {
    let x = (rnd_v(n) as Nat).norm()
    if x.length() == 0 {
        x.set_word(1)
    }
    return x
}

//x:linkname benchmark_nat_mul_inner math/big.benchmarkNatMul
function benchmark_nat_mul_inner(mutable b: &testing::B, nwords: integer) {
    let x = rnd_nat(nwords)
    let y = rnd_nat(nwords)
    let z: Nat = nil
    b.reset_timer()
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            z.mul_inner(nil, x, y)
            i += 1
        }
    }
}

//x:linkname mul_bench_sizes math/big.mulBenchSizes
let mul_bench_sizes = [10, 100, 1000, 10000, 100000]

//x:linkname benchmark_nat_mul math/big.BenchmarkNatMul
export function benchmark_nat_mul(mutable b: &testing::B) {
    for n in mul_bench_sizes {
        if is_race_builder and n > 1e3 {
            continue
        }
        b.run(fmt::sprintf("%d", n), function(b: &testing::B) {
            benchmark_nat_mul_inner(b, n)
        })
    }
}

//x:linkname test_nlz math/big.TestNLZ
export function test_nlz(mutable t: &testing::T) {
    let mutable x: Word = B >> 1
    {
        let mutable i = 0
        while i <= W {
            if nlz(x) as integer != i {
                t.errorf("failed at %x: got %d want %d", x, nlz(x), i)
            }
            x >>= 1
            i += 1
        }
    }
}

struct ShiftTest {
    in: Nat,
    shift: uint,
    out: Nat,
}

//x:linkname left_shift_tests math/big.leftShiftTests
let left_shift_tests: [ShiftTest] = [
    ShiftTest { in: nil, shift: 0, out: nil }, ShiftTest { in: nil, shift: 1, out: nil },
    ShiftTest { in: nat_one, shift: 0, out: nat_one },
    ShiftTest { in: nat_one, shift: 1, out: nat_two },
    ShiftTest { in: Nat { 1 << (W - 1) }, shift: 1, out: Nat { 0 } },
    ShiftTest { in: Nat { 1 << (W - 1), 0 }, shift: 1, out: Nat { 0, 1 } }
]

//x:linkname test_shift_left math/big.TestShiftLeft
export function test_shift_left(mutable t: &testing::T) {
    for (i, test) in left_shift_tests {
        let mutable z: Nat = nil
        z = z.lsh(test.in, test.shift)
        for (j, d) in test.out {
            if j >= z.length() or z[j] != d {
                t.errorf("#%d: got: %v want: %v", i, z, test.out)
                break
            }
        }
    }
}

//x:linkname right_shift_tests math/big.rightShiftTests
let right_shift_tests: [ShiftTest] = [
    ShiftTest { in: nil, shift: 0, out: nil }, ShiftTest { in: nil, shift: 1, out: nil },
    ShiftTest { in: nat_one, shift: 0, out: nat_one },
    ShiftTest { in: nat_one, shift: 1, out: nil },
    ShiftTest { in: nat_two, shift: 1, out: nat_one },
    ShiftTest { in: Nat { 0, 1 }, shift: 1, out: Nat { 1 << (W - 1) } },
    ShiftTest { in: Nat { 2, 1, 1 }, shift: 1, out: Nat { (1 << (W - 1)) + 1, 1 << (W - 1) } }
]

//x:linkname test_shift_right math/big.TestShiftRight
export function test_shift_right(mutable t: &testing::T) {
    for (i, test) in right_shift_tests {
        let mutable z: Nat = nil
        z = z.rsh(test.in, test.shift)
        for (j, d) in test.out {
            if j >= z.length() or z[j] != d {
                t.errorf("#%d: got: %v want: %v", i, z, test.out)
                break
            }
        }
    }
}

//x:linkname benchmark_zero_shifts math/big.BenchmarkZeroShifts
export function benchmark_zero_shifts(mutable b: &testing::B) {
    let x = rnd_nat(800)
    b.run("Lsh", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                let z: Nat = nil
                z.lsh(x, 0)
                i += 1
            }
        }
    })
    b.run("LshSame", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                x.lsh(x, 0)
                i += 1
            }
        }
    })
    b.run("Rsh", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                let z: Nat = nil
                z.rsh(x, 0)
                i += 1
            }
        }
    })
    b.run("RshSame", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                x.rsh(x, 0)
                i += 1
            }
        }
    })
}

struct ModWTest {
    in: string,
    dividend: string,
    out: string,
}

//x:linkname mod_w_tests32 math/big.modWTests32
let mod_w_tests32: [ModWTest] = [ModWTest { in: "23492635982634928349238759823742", dividend: "252341", out: "220170" }]

//x:linkname mod_w_tests64 math/big.modWTests64
let mod_w_tests64: [ModWTest] = [ModWTest { in: "6527895462947293856291561095690465243862946", dividend: "524326975699234", out: "375066989628668" }]

//x:linkname run_mod_w_tests math/big.runModWTests
function run_mod_w_tests(mutable t: &testing::T, tests: [ModWTest]) {
    for (i, test) in tests {
        let (in, _) = (&Int {}).set_string(test.in, 10)
        let (d, _) = (&Int {}).set_string(test.dividend, 10)
        let (out, _) = (&Int {}).set_string(test.out, 10)
        let r = in.abs_field.mod_w(d.abs_field[0])
        if r != out.abs_field[0] {
            t.errorf("#%d failed: got %d want %s", i, r, out)
        }
    }
}

//x:linkname test_mod_w math/big.TestModW
export function test_mod_w(t: &testing::T) {
    if W >= 32 {
        run_mod_w_tests(t, mod_w_tests32)
    }
    if W >= 64 {
        run_mod_w_tests(t, mod_w_tests64)
    }
}

//x:linkname montgomery_tests math/big.montgomeryTests
let montgomery_tests: [struct { x: string, y: string, m: string, k0: uint64, out32: string, out64: string }] = [struct { x: string, y: string, m: string, k0: uint64, out32: string, out64: string } {
    x: "0xffffffffffffffffffffffffffffffffffffffffffffffffe",
    y: "0xffffffffffffffffffffffffffffffffffffffffffffffffe",
    m: "0xfffffffffffffffffffffffffffffffffffffffffffffffff",
    k0: 1,
    out32: "0x1000000000000000000000000000000000000000000",
    out64: "0x10000000000000000000000000000000000",
}, struct { x: string, y: string, m: string, k0: uint64, out32: string, out64: string } {
    x: "0x000000000ffffff5",
    y: "0x000000000ffffff0",
    m: "0x0000000010000001",
    k0: 0xff0000000fffffff,
    out32: "0x000000000bfffff4",
    out64: "0x0000000003400001",
}, struct { x: string, y: string, m: string, k0: uint64, out32: string, out64: string } {
    x: "0x0000000080000000",
    y: "0x00000000ffffffff",
    m: "0x1000000000000001",
    k0: 0xfffffffffffffff,
    out32: "0x0800000008000001",
    out64: "0x0800000008000001",
}, struct { x: string, y: string, m: string, k0: uint64, out32: string, out64: string } {
    x: "0x0000000080000000",
    y: "0x0000000080000000",
    m: "0xffffffff00000001",
    k0: 0xfffffffeffffffff,
    out32: "0xbfffffff40000001",
    out64: "0xbfffffff40000001",
}, struct { x: string, y: string, m: string, k0: uint64, out32: string, out64: string } {
    x: "0x0000000080000000",
    y: "0x0000000080000000",
    m: "0x00ffffff00000001",
    k0: 0xfffffeffffffff,
    out32: "0xbfffff40000001",
    out64: "0xbfffff40000001",
}, struct { x: string, y: string, m: string, k0: uint64, out32: string, out64: string } {
    x: "0x0000000080000000",
    y: "0x0000000080000000",
    m: "0x0000ffff00000001",
    k0: 0xfffeffffffff,
    out32: "0xbfff40000001",
    out64: "0xbfff40000001",
}, struct { x: string, y: string, m: string, k0: uint64, out32: string, out64: string } {
    x: "0x3321ffffffffffffffffffffffffffff00000000000022222623333333332bbbb888c0",
    y: "0x3321ffffffffffffffffffffffffffff00000000000022222623333333332bbbb888c0",
    m: "0x33377fffffffffffffffffffffffffffffffffffffffffffff0000000000022222eee1",
    k0: 0xdecc8f1249812adf,
    out32: "0x04eb0e11d72329dc0915f86784820fc403275bf2f6620a20e0dd344c5cd0875e50deb5",
    out64: "0x0d7144739a7d8e11d72329dc0915f86784820fc403275bf2f61ed96f35dd34dbb3d6a0",
}, struct { x: string, y: string, m: string, k0: uint64, out32: string, out64: string } {
    x: "0x10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000ffffffffffffffffffffffffffffffff00000000000022222223333333333444444444",
    y: "0x10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000ffffffffffffffffffffffffffffffff999999999999999aaabbbbbbbbcccccccccccc",
    m: "0xffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff33377fffffffffffffffffffffffffffffffffffffffffffff0000000000022222eee1",
    k0: 0xdecc8f1249812adf,
    out32: "0x5c0d52f451aec609b15da8e5e5626c4eaa88723bdeac9d25ca9b961269400410ca208a16af9c2fb07d7a11c7772cba02c22f9711078d51a3797eb18e691295293284d988e349fa6deba46b25a4ecd9f715",
    out64: "0x92fcad4b5c0d52f451aec609b15da8e5e5626c4eaa88723bdeac9d25ca9b961269400410ca208a16af9c2fb07d799c32fe2f3cc5422f9711078d51a3797eb18e691295293284d8f5e69caf6decddfe1df6",
}]

//x:linkname test_montgomery math/big.TestMontgomery
export function test_montgomery(mutable t: &testing::T) {
    let mutable stk = get_stack()
    defer stk.free()
    let one = new_int(1)
    let b = (&Int {}).lsh(one, W)
    for (i, test) in montgomery_tests {
        let mutable x = nat_from_string(test.x)
        let mutable y = nat_from_string(test.y)
        let m = nat_from_string(test.m)
        while x.length() < m.length() {
            x = x.appending(0)
        }
        while y.length() < m.length() {
            y = y.appending(0)
        }
        if x.cmp(m) > 0 {
            let (_, r) = (nil as Nat).div(stk, nil, x, m)
            t.errorf("#%d: x > m (0x%s > 0x%s; use 0x%s)", i, x.utoa(16), m.utoa(16), r.utoa(16))
        }
        if y.cmp(m) > 0 {
            let (_, r) = (nil as Nat).div(stk, nil, x, m)
            t.errorf("#%d: y > m (0x%s > 0x%s; use 0x%s)", i, y.utoa(16), m.utoa(16), r.utoa(16))
        }
        let mutable out: Nat = nil
        if W == 32 {
            out = nat_from_string(test.out32)
        } else {
            out = nat_from_string(test.out64)
        }
        let xi = &Int { abs_field: x }
        let yi = &Int { abs_field: y }
        let mi = &Int { abs_field: m }
        let p = (&Int {}).mod((&Int {}).mul(xi, (&Int {}).mul(yi, (&Int {}).mod_inverse((&Int {}).lsh(one, (m.length() as uint) * W), mi))), mi)
        if out.cmp(p.abs_field.norm()) != 0 {
            t.errorf("#%d: out in table=0x%s, computed=0x%s", i, out.utoa(16), p.abs_field.norm().utoa(16))
        }
        let mutable k = (&Int {}).mod(&Int { abs_field: m }, b)
        k = (&Int {}).sub(b, k)
        k = (&Int {}).mod(k, b)
        let k0 = (&Int {}).mod_inverse(k, b).uint64() as Word
        if k0 != test.k0 as Word {
            t.errorf("#%d: k0 in table=%#x, computed=%#x\n", i, test.k0, k0)
        }
        let mutable z = (nil as Nat).montgomery(x, y, m, k0, m.length())
        z = z.norm()
        if z.cmp(out) != 0 {
            t.errorf("#%d: got 0x%s want 0x%s", i, z.utoa(16), out.utoa(16))
        }
    }
}

//x:linkname exp_nn_tests math/big.expNNTests
let exp_nn_tests: [struct { x: string, y: string, m: string, out: string }] = [struct { x: string, y: string, m: string, out: string } { x: "0", y: "0", m: "0", out: "1" }, struct { x: string, y: string, m: string, out: string } { x: "0", y: "0", m: "1", out: "0" }, struct { x: string, y: string, m: string, out: string } { x: "1", y: "1", m: "1", out: "0" }, struct { x: string, y: string, m: string, out: string } { x: "2", y: "1", m: "1", out: "0" }, struct { x: string, y: string, m: string, out: string } { x: "2", y: "2", m: "1", out: "0" }, struct { x: string, y: string, m: string, out: string } { x: "10", y: "100000000000", m: "1", out: "0" }, struct { x: string, y: string, m: string, out: string } {
    x: "0x8000000000000000",
    y: "2",
    m: "",
    out: "0x40000000000000000000000000000000",
}, struct { x: string, y: string, m: string, out: string } { x: "0x8000000000000000", y: "2", m: "6719", out: "4944" }, struct { x: string, y: string, m: string, out: string } { x: "0x8000000000000000", y: "3", m: "6719", out: "5447" }, struct { x: string, y: string, m: string, out: string } { x: "0x8000000000000000", y: "1000", m: "6719", out: "1603" }, struct { x: string, y: string, m: string, out: string } {
    x: "0x8000000000000000",
    y: "1000000",
    m: "6719",
    out: "3199",
}, struct { x: string, y: string, m: string, out: string } {
    x: "2938462938472983472983659726349017249287491026512746239764525612965293865296239471239874193284792387498274256129746192347",
    y: "298472983472983471903246121093472394872319615612417471234712061",
    m: "29834729834729834729347290846729561262544958723956495615629569234729836259263598127342374289365912465901365498236492183464",
    out: "23537740700184054162508175125554701713153216681790245129157191391322321508055833908509185839069455749219131480588829346291",
}, struct { x: string, y: string, m: string, out: string } {
    x: "11521922904531591643048817447554701904414021819823889996244743037378330903763518501116638828335352811871131385129455853417360623007349090150042001944696604737499160174391019030572483602867266711107136838523916077674888297896995042968746762200926853379",
    y: "426343618817810911523",
    m: "444747819283133684179",
    out: "42",
}, struct { x: string, y: string, m: string, out: string } { x: "375", y: "249", m: "388", out: "175" }, struct { x: string, y: string, m: string, out: string } { x: "375", y: "18446744073709551801", m: "388", out: "175" }, struct { x: string, y: string, m: string, out: string } { x: "0", y: "0x40000000000000", m: "0x200", out: "0" }, struct { x: string, y: string, m: string, out: string } {
    x: "0xeffffff900002f00",
    y: "0x40000000000000",
    m: "0x200",
    out: "0",
}, struct { x: string, y: string, m: string, out: string } { x: "5", y: "1435700818", m: "72", out: "49" }, struct { x: string, y: string, m: string, out: string } {
    x: "0xffff",
    y: "0x300030003000300030003000300030003000302a3000300030003000300030003000300030003000300030003000300030003030623066307f3030783062303430383064303630343036",
    m: "0x300000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
    out: "0xa3f94c08b0b90e87af637cacc9383f7ea032352b8961fc036a52b659b6c9b33491b335ffd74c927f64ddd62cfca0001",
}]

//x:linkname test_exp_nn math/big.TestExpNN
export function test_exp_nn(mutable t: &testing::T) {
    let mutable stk = get_stack()
    defer stk.free()
    for (i, test) in exp_nn_tests {
        let x = nat_from_string(test.x)
        let y = nat_from_string(test.y)
        let out = nat_from_string(test.out)
        let mutable m: Nat = nil
        if test.m.length() > 0 {
            m = nat_from_string(test.m)
        }
        let z = (nil as Nat).exp_nn(stk, x, y, m, false)
        if z.cmp(out) != 0 {
            t.errorf("#%d got %s want %s", i, z.utoa(10), out.utoa(10))
        }
    }
}

//x:linkname fuzz_exp_mont math/big.FuzzExpMont
export function fuzz_exp_mont(mutable f: &testing::F) {
    f.fuzz(function(mutable t: &testing::T, x1: uint, x2: uint, x3: uint, y1: uint, y2: uint, y3: uint, m1: uint, m2: uint, m3: uint) {
        if m1 == 0 and m2 == 0 and m3 == 0 {
            return
        }
        let x = (&Int {}).set_bits([x1 as Word, x2 as Word, x3 as Word])
        let y = (&Int {}).set_bits([y1 as Word, y2 as Word, y3 as Word])
        let m = (&Int {}).set_bits([m1 as Word, m2 as Word, m3 as Word])
        let mutable out = (&Int {}).exp(x, y, m)
        let want = (&Int {}).exp_slow(x, y, m)
        if out.cmp(want) != 0 {
            t.errorf("x = %#x\ny=%#x\nz=%#x\nout=%#x\nwant=%#x\ndc: 16o 16i %X %X %X |p", x, y, m, out, want, x, y, m)
        }
    })
}

//x:linkname benchmark_exp3_power math/big.BenchmarkExp3Power
export function benchmark_exp3_power(mutable b: &testing::B) {
    let mutable stk = get_stack()
    defer stk.free()
    const X = 3
    for y in (([Word]) { 0x10, 0x40, 0x100, 0x400, 0x1000, 0x4000, 0x10000, 0x40000, 0x100000, 0x400000 }) {
        b.run(fmt::sprintf("%#x", y), function(b: &testing::B) {
            let z: Nat = nil
            {
                let mutable i = 0
                while i < b.n {
                    z.exp_ww(stk, X, y)
                    i += 1
                }
            }
        })
    }
}

function fibo(n: integer) -> Nat {
    when n is {
        0 => {
            return nil
        }
        1 => {
            return Nat { 1 }
        }
    }
    let mutable f0 = fibo(0)
    let mutable f1 = fibo(1)
    let mutable f2: Nat = nil
    {
        let mutable i = 1
        while i < n {
            f2 = f2.add(f0, f1)
            (f0, f1, f2) = (f1, f2, f0)
            i += 1
        }
    }
    return f1
}

//x:linkname fibo_nums math/big.fiboNums
let fibo_nums = [
    "0", "55", "6765", "832040", "102334155", "12586269025", "1548008755920",
    "190392490709135", "23416728348467685", "2880067194370816120", "354224848179261915075"
]

//x:linkname test_fibo math/big.TestFibo
export function test_fibo(mutable t: &testing::T) {
    for (i, want) in fibo_nums {
        let n = i * 10
        let got = fibo(n).utoa(10) as string
        if got != want {
            t.errorf("fibo(%d) failed: got %s want %s", n, got, want)
        }
    }
}

//x:linkname benchmark_fibo math/big.BenchmarkFibo
export function benchmark_fibo(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            fibo(1e0)
            fibo(1e1)
            fibo(1e2)
            fibo(1e3)
            fibo(1e4)
            fibo(1e5)
            i += 1
        }
    }
}

//x:linkname bit_tests math/big.bitTests
let bit_tests: [struct { x: string, i: uint, want: uint }] = [
    struct { x: string, i: uint, want: uint } { x: "0", i: 0, want: 0 },
    struct { x: string, i: uint, want: uint } { x: "0", i: 1, want: 0 },
    struct { x: string, i: uint, want: uint } { x: "0", i: 1000, want: 0 },
    struct { x: string, i: uint, want: uint } { x: "0x1", i: 0, want: 1 },
    struct { x: string, i: uint, want: uint } { x: "0x10", i: 0, want: 0 },
    struct { x: string, i: uint, want: uint } { x: "0x10", i: 3, want: 0 },
    struct { x: string, i: uint, want: uint } { x: "0x10", i: 4, want: 1 },
    struct { x: string, i: uint, want: uint } { x: "0x10", i: 5, want: 0 },
    struct { x: string, i: uint, want: uint } { x: "0x8000000000000000", i: 62, want: 0 },
    struct { x: string, i: uint, want: uint } { x: "0x8000000000000000", i: 63, want: 1 },
    struct { x: string, i: uint, want: uint } { x: "0x8000000000000000", i: 64, want: 0 },
    struct { x: string, i: uint, want: uint } { x: "0x3" + strings::repeat("0", 32), i: 127, want: 0 },
    struct { x: string, i: uint, want: uint } { x: "0x3" + strings::repeat("0", 32), i: 128, want: 1 },
    struct { x: string, i: uint, want: uint } { x: "0x3" + strings::repeat("0", 32), i: 129, want: 1 },
    struct { x: string, i: uint, want: uint } { x: "0x3" + strings::repeat("0", 32), i: 130, want: 0 }
]

//x:linkname test_bit math/big.TestBit
export function test_bit(mutable t: &testing::T) {
    for (i, test) in bit_tests {
        let x = nat_from_string(test.x)
        {
            let got = x.bit(test.i)
            if got != test.want {
                t.errorf("#%d: %s.bit(%d) = %v; want %v", i, test.x, test.i, got, test.want)
            }
        }
    }
}

//x:linkname sticky_tests math/big.stickyTests
let sticky_tests: [struct { x: string, i: uint, want: uint }] = [
    struct { x: string, i: uint, want: uint } { x: "0", i: 0, want: 0 },
    struct { x: string, i: uint, want: uint } { x: "0", i: 1, want: 0 },
    struct { x: string, i: uint, want: uint } { x: "0", i: 1000, want: 0 },
    struct { x: string, i: uint, want: uint } { x: "0x1", i: 0, want: 0 },
    struct { x: string, i: uint, want: uint } { x: "0x1", i: 1, want: 1 },
    struct { x: string, i: uint, want: uint } { x: "0x1350", i: 0, want: 0 },
    struct { x: string, i: uint, want: uint } { x: "0x1350", i: 4, want: 0 },
    struct { x: string, i: uint, want: uint } { x: "0x1350", i: 5, want: 1 },
    struct { x: string, i: uint, want: uint } { x: "0x8000000000000000", i: 63, want: 0 },
    struct { x: string, i: uint, want: uint } { x: "0x8000000000000000", i: 64, want: 1 },
    struct { x: string, i: uint, want: uint } { x: "0x1" + strings::repeat("0", 100), i: 400, want: 0 },
    struct { x: string, i: uint, want: uint } { x: "0x1" + strings::repeat("0", 100), i: 401, want: 1 }
]

//x:linkname test_sticky math/big.TestSticky
export function test_sticky(mutable t: &testing::T) {
    for (i, test) in sticky_tests {
        let x = nat_from_string(test.x)
        {
            let got = x.sticky(test.i)
            if got != test.want {
                t.errorf("#%d: %s.sticky(%d) = %v; want %v", i, test.x, test.i, got, test.want)
            }
        }
        if test.want == 1 {
            {
                let mutable d = 1 as uint
                while d <= 3 {
                    {
                        let got = x.sticky(test.i + d)
                        if got != 1 {
                            t.errorf("#%d: %s.sticky(%d) = %v; want %v", i, test.x, test.i + d, got, 1)
                        }
                    }
                    d += 1
                }
            }
        }
    }
}

//x:linkname benchmark_nat_sqr_inner math/big.benchmarkNatSqr
function benchmark_nat_sqr_inner(mutable b: &testing::B, nwords: integer) {
    let x = rnd_nat(nwords)
    let z: Nat = nil
    b.reset_timer()
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            z.sqr(nil, x)
            i += 1
        }
    }
}

//x:linkname sqr_bench_sizes math/big.sqrBenchSizes
let sqr_bench_sizes = [1, 2, 3, 5, 8, 10, 20, 30, 50, 80, 100, 200, 300, 500, 800, 1000, 10000, 100000]

//x:linkname benchmark_nat_sqr math/big.BenchmarkNatSqr
export function benchmark_nat_sqr(mutable b: &testing::B) {
    for n in sqr_bench_sizes {
        if is_race_builder and n > 1e3 {
            continue
        }
        b.run(fmt::sprintf("%d", n), function(b: &testing::B) {
            benchmark_nat_sqr_inner(b, n)
        })
    }
}

//x:linkname sub_mod2_n_tests math/big.subMod2NTests
let sub_mod2_n_tests: [struct { x: string, y: string, n: uint, z: string }] = [struct { x: string, y: string, n: uint, z: string } { x: "1", y: "2", n: 0, z: "0" }, struct { x: string, y: string, n: uint, z: string } { x: "1", y: "0", n: 1, z: "1" }, struct { x: string, y: string, n: uint, z: string } { x: "0", y: "1", n: 1, z: "1" }, struct { x: string, y: string, n: uint, z: string } { x: "3", y: "5", n: 3, z: "6" }, struct { x: string, y: string, n: uint, z: string } { x: "5", y: "3", n: 3, z: "2" }, struct { x: string, y: string, n: uint, z: string } {
    x: "36893488147419103232",
    y: "73786976294838206463",
    n: 67,
    z: "110680464442257309697",
}, struct { x: string, y: string, n: uint, z: string } {
    x: "73786976294838206463",
    y: "36893488147419103232",
    n: 67,
    z: "36893488147419103231",
}]

//x:linkname test_nat_sub_mod2_n math/big.TestNatSubMod2N
export function test_nat_sub_mod2_n(mutable t: &testing::T) {
    for mode in (([string]) { "noalias", "aliasX", "aliasY" }) {
        t.run(mode, function(mutable t: &testing::T) {
            for tt in sub_mod2_n_tests {
                let x0 = nat_from_string(tt.x)
                let y0 = nat_from_string(tt.y)
                let want = nat_from_string(tt.z)
                let x = (nil as Nat).set(x0)
                let y = (nil as Nat).set(y0)
                let mutable z: Nat = nil
                when mode is {
                    "aliasX" => {
                        z = x
                    }
                    "aliasY" => {
                        z = y
                    }
                }
                z = z.sub_mod2_n(x, y, tt.n)
                if z.cmp(want) != 0 {
                    t.fatalf("subMod2N(%d, %d, %d) = %d, want %d", x0, y0, tt.n, z, want)
                }
                if mode != "aliasX" and x.cmp(x0) != 0 {
                    t.fatalf("subMod2N(%d, %d, %d) modified x", x0, y0, tt.n)
                }
                if mode != "aliasY" and y.cmp(y0) != 0 {
                    t.fatalf("subMod2N(%d, %d, %d) modified y", x0, y0, tt.n)
                }
            }
        })
    }
}

//x:linkname benchmark_nat_set_bytes math/big.BenchmarkNatSetBytes
export function benchmark_nat_set_bytes(mutable b: &testing::B) {
    const MAX_LENGTH = 128
    let lengths = [8, 24, MAX_LENGTH, 7, 23, MAX_LENGTH - 1]
    let n = Nat::with_length(MAX_LENGTH / W)
    let buf = ([byte])::with_length(MAX_LENGTH)
    for l in lengths {
        b.run(fmt::sprint(l), function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    n.set_bytes(buf[..<l])
                    i += 1
                }
            }
        })
    }
}

//x:linkname test_nat_div math/big.TestNatDiv
export function test_nat_div(mutable t: &testing::T) {
    let mutable stk = get_stack()
    defer stk.free()
    let sizes = [1, 2, 5, 8, 15, 25, 40, 65, 100, 200, 500, 800, 1500, 2500, 4000, 6500, 10000]
    for i in sizes {
        for j in sizes {
            let a = rnd_nat1(i)
            let mutable b = rnd_nat1(j)
            if b.length() == 1 and b[0] == 1 {
                b[0] = 2
            }
            let mutable c = rnd_nat1(b.length())
            if c.length() == b.length() and c[c.length() - 1] >= b[b.length() - 1] {
                c[c.length() - 1] = 0
                c = c.norm()
            }
            let mutable x = (nil as Nat).mul_inner(stk, a, b)
            x = x.add(x, c)
            let mutable q: Nat = nil
            let mutable r: Nat = nil
            (q, r) = q.div(stk, r, x, b)
            if q.cmp(a) != 0 {
                t.fatalf("wrong quotient: got %s; want %s for %s/%s", q.utoa(10), a.utoa(10), x.utoa(10), b.utoa(10))
            }
            if r.cmp(c) != 0 {
                t.fatalf("wrong remainder: got %s; want %s for %s/%s", r.utoa(10), c.utoa(10), x.utoa(10), b.utoa(10))
            }
        }
    }
}

//x:linkname test_issue37499 math/big.TestIssue37499
// test_issue37499 triggers the edge case of divBasic where
// the inaccurate estimate of the first word's quotient
// happens at the very beginning of the loop.
export function test_issue37499(mutable t: &testing::T) {
    let mutable stk = get_stack()
    defer stk.free()
    let u = nat_from_string("0x2b6c385a05be027f5c22005b63c42a1165b79ff510e1706b39f8489c1d28e57bb5ba4ef9fd9387a3e344402c0a453381")
    let v = nat_from_string("0x2b6c385a05be027f5c22005b63c42a1165b79ff510e1706c")
    let mutable q = (nil as Nat).make(8)
    q.div_basic(stk, u, v)
    q = q.norm()
    {
        let s = q.utoa(16) as string
        if s != "fffffffffffffffffffffffffffffffffffffffffffffffb" {
            t.fatalf("incorrect quotient: %s", s)
        }
    }
}

//x:linkname test_issue42552 math/big.TestIssue42552
// test_issue42552 triggers an edge case of recursive division
// where the first division loop is never entered, and correcting
// the remainder takes exactly two iterations in the final loop.
export function test_issue42552(t: &testing::T) {
    let mutable stk = get_stack()
    defer stk.free()
    let u = nat_from_string("0xc23b166884c3869092a520eceedeced2b00847bd256c9cf3b2c5e2227c15bd5e6ee7ef8a2f49236ad0eedf2c8a3b453cf6e0706f64285c526b372c4b1321245519d430540804a50b7ca8b6f1b34a2ec05cdbc24de7599af112d3e3c8db347e8799fe70f16e43c6566ba3aeb169463a3ecc486172deb2d9b80a3699c776e44fef20036bd946f1b4d054dd88a2c1aeb986199b0b2b7e58c42288824b74934d112fe1fc06e06b4d99fe1c5e725946b23210521e209cd507cce90b5f39a523f27e861f9e232aee50c3f585208b4573dcc0b897b6177f2ba20254fd5c50a033e849dee1b3a93bd2dc44ba8ca836cab2c2ae50e50b126284524fa0187af28628ff0face68d87709200329db1392852c8b8963fbe3d05fb1efe19f0ed5ca9fadc2f96f82187c24bb2512b2e85a66333a7e176605695211e1c8e0b9b9e82813e50654964945b1e1e66a90840396c7d10e23e47f364d2d3f660fa54598e18d1ca2ea4fe4f35a40a11f69f201c80b48eaee3e2e9b0eda63decf92bec08a70f731587d4ed0f218d5929285c8b2ccbc497e20db42de73885191fa453350335990184d8df805072f958d5354debda38f5421effaaafd6cb9b721ace74be0892d77679f62a4a126697cd35797f6858193da4ba1770c06aea2e5c59ec04b8ea26749e61b72ecdde403f3bc7e5e546cd799578cc939fa676dfd5e648576d4a06cbadb028adc2c0b461f145b2321f42e5e0f3b4fb898ecd461df07a6f5154067787bf74b5cc5c03704a1ce47494961931f0263b0aac32505102595957531a2de69dd71aac51f8a49902f81f21283dbe8e21e01e5d82517868826f86acf338d935aa6b4d5a25c8d540389b277dd9d64569d68baf0f71bd03dba45b92a7fc052601d1bd011a2fc6790a23f97c6fa5caeea040ab86841f268d39ce4f7caf01069df78bba098e04366492f0c2ac24f1bf16828752765fa523c9a4d42b71109d123e6be8c7b1ab3ccf8ea03404075fe1a9596f1bba1d267f9a7879ceece514818316c9c0583469d2367831fc42b517ea028a28df7c18d783d16ea2436cee2b15d52db68b5dfdee6b4d26f0905f9b030c911a04d078923a4136afea96eed6874462a482917353264cc9bee298f167ac65a6db4e4eda88044b39cc0b33183843eaa946564a00c3a0ab661f2c915e70bf0bb65bfbb6fa2eea20aed16bf2c1a1d00ec55fb4ff2f76b8e462ea70c19efa579c9ee78194b86708fdae66a9ce6e2cf3d366037798cfb50277ba6d2fd4866361022fd788ab7735b40b8b61d55e32243e06719e53992e9ac16c9c4b6e6933635c3c47c8f7e73e17dd54d0dd8aeba5d76de46894e7b3f9d3ec25ad78ee82297ba69905ea0fa094b8667faa2b8885e2187b3da80268aa1164761d7b0d6de206b676777348152b8ae1d4afed753bc63c739a5ca8ce7afb2b241a226bd9e502baba391b5b13f5054f070b65a9cf3a67063bfaa803ba390732cd03888f664023f888741d04d564e0b5674b0a183ace81452001b3fbb4214c77d42ca75376742c471e58f67307726d56a1032bd236610cbcbcd03d0d7a452900136897dc55bb3ce959d10d4e6a10fb635006bd8c41cd9ded2d3dfdd8f2e229590324a7370cb2124210b2330f4c56155caa09a2564932ceded8d92c79664dcdeb87faad7d3da006cc2ea267ee3df41e9677789cc5a8cc3b83add6491561b3047919e0648b1b2e97d7ad6f6c2aa80cab8e9ae10e1f75b1fdd0246151af709d259a6a0ed0b26bd711024965ecad7c41387de45443defce53f66612948694a6032279131c257119ed876a8e805dfb49576ef5c563574115ee87050d92d191bc761ef51d966918e2ef925639400069e3959d8fe19f36136e947ff430bf74e71da0aa5923b00000000")
    let v = nat_from_string("0x838332321d443a3d30373d47301d47073847473a383d3030f25b3d3d3e00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000002e00000000000000000041603038331c3d32f5303441e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e0e01c0a5459bfc7b9be9fcbb9d2383840464319434707303030f43a32f53034411c0a5459413820878787878787878787878787878787878787878787878787878787878787878787870630303a3a30334036605b923a6101f83638413943413960204337602043323801526040523241846038414143015238604060328452413841413638523c0240384141364036605b923a6101f83638413943413960204334602043323801526040523241846038414143015238604060328452413841413638523c02403841413638433030f25a8b83838383838383838383838383838383837d838383ffffffffffffffff838383838383838383000000000000000000030000007d26e27c7c8b83838383838383838383838383838383837d838383ffffffffffffffff83838383838383838383838383838383838383838383435960f535073030f3343200000000000000011881301938343030fa398383300000002300000000000000000000f11af4600c845252904141364138383c60406032414443095238010241414303364443434132305b595a15434160b042385341ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff47476043410536613603593a6005411c437405fcfcfcfcfcfcfc0000000000005a3b075815054359000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000")
    let q = (nil as Nat).make(16)
    q.div(stk, q, u, v)
}

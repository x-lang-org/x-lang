// skip
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Usage:
// fibo <n>     compute fibonacci(n), n must be >= 0
// fibo -bench  benchmark fibonacci computation (takes about 1 min)
//
// Additional flags:
// -half        add values using two half-digit additions
// -opt         optimize memory allocation through reuse
// -short       only print the first 10 digits of very large fibonacci numbers
// Command fibo is a stand-alone test and benchmark to
// evaluate the performance of bignum arithmetic written
// entirely in Go.

// X 0.0.1 — test/fibo.x
module main

import flag
import fmt
import math.big
import os
import strconv
import testing
import text.tabwriter
import time

let bench = flag::bool_val("bench", false, "run benchmarks")

let half = flag::bool_val("half", false, "use half-digit addition")

let opt = flag::bool_val("opt", false, "optimize memory usage")

let short = flag::bool_val("short", false, "only print first 10 digits of result")

// A large natural number is represented by a nat, each "digit" is
// a big.Word; the value zero corresponds to the empty nat slice.
type Nat = [big::Word]

export const W = 1 << (5 + (~(0 as big::Word) >> 63))

function (z: Nat).make(n: integer) -> Nat {
    if n <= z.capacity() {
        return z[..<n]
    }
    // Choosing a good value for e has significant performance impact
    // because it increases the chance that a value can be reused.
    const E = 4
    return Nat::with_length_and_capacity(n, n + E)
}

// z = x
function (mutable z: Nat).set(x: Nat) -> Nat {
    z = z.make(x.length())
    z.copy_from(x)
    return z
}

// z = x + y
// (like add, but operating on half-digits at a time)
function (mutable z: Nat).half_add(x: Nat, y: Nat) -> Nat {
    let mutable m = x.length()
    let n = y.length()
    when {
        m < n => {
            return z.add(y, x)
        }
        m == 0 => {
            return z.make(0)
        }
        n == 0 => {
            return z.set(x)
        }
    }
    const W2 = W / 2
    const M2 = (1 << W2) - 1
    z = z.make(m + 1)
    let mutable c: big::Word = 0
    {
        let mutable i = 0
        while i < n {
            c += (x[i] & M2) + (y[i] & M2)
            let d = c & M2
            c >>= W2
            c += (x[i] >> W2) + (y[i] >> W2)
            z[i] = (c << W2) | d
            c >>= W2
            i += 1
        }
    }
    {
        let mutable i = n
        while i < m {
            c += x[i] & M2
            let d = c & M2
            c >>= W2
            c += x[i] >> W2
            z[i] = (c << W2) | d
            c >>= W2
            i += 1
        }
    }
    if c != 0 {
        z[m] = c
        m += 1
    }
    return z[..<m]
}

// z = x + y
function (mutable z: Nat).add(x: Nat, y: Nat) -> Nat {
    let mutable m = x.length()
    let n = y.length()
    when {
        m < n => {
            return z.add(y, x)
        }
        m == 0 => {
            return z.make(0)
        }
        n == 0 => {
            return z.set(x)
        }
    }
    z = z.make(m + 1)
    let mutable c: big::Word = 0
    for (i, xi) in x[..<n] {
        let yi = y[i]
        let zi = xi + yi + c
        z[i] = zi
        c = ((xi & yi) | ((xi | yi) & ~zi)) >> (W - 1)
    }
    for (i, xi) in x[n..] {
        let zi = xi + c
        z[n + i] = zi
        c = (xi & ~zi) >> (W - 1)
        if c == 0 {
            z[n + i + 1..].copy_from(x[i + 1..])
            break
        }
    }
    if c != 0 {
        z[m] = c
        m += 1
    }
    return z[..<m]
}

function bitlen(mutable x: big::Word) -> integer {
    let mutable n = 0
    while x > 0 {
        x >>= 1
        n += 1
    }
    return n
}

function (x: Nat).bitlen() -> integer {
    {
        let i = x.length()
        if i > 0 {
            return (i - 1) * W + bitlen(x[i - 1])
        }
    }
    return 0
}

export function (x: Nat).string() -> string {
    const SHORT_LEN = 10
    let mutable s = (&big::Int {}).set_bits(x).string()
    if *short and s.length() > SHORT_LEN {
        s = s[..<SHORT_LEN] + "..."
    }
    return s
}

function fibo(n: integer, half: boolean, opt: boolean) -> Nat {
    when n is {
        0 => {
            return nil
        }
        1 => {
            return [1]
        }
    }
    let mutable f0 = nil as Nat
    let mutable f1: Nat = [1]
    if half {
        if opt {
            let mutable f2: Nat = nil
            {
                let mutable i = 1
                while i < n {
                    f2 = f2.half_add(f1, f0)
                    (f0, f1, f2) = (f1, f2, f0)
                    i += 1
                }
            }
        } else {
            {
                let mutable i = 1
                while i < n {
                    let f2 = (nil as Nat).half_add(f1, f0)
                    (f0, f1) = (f1, f2)
                    i += 1
                }
            }
        }
    } else {
        if opt {
            let mutable f2: Nat = nil
            {
                let mutable i = 1
                while i < n {
                    f2 = f2.add(f1, f0)
                    (f0, f1, f2) = (f1, f2, f0)
                    i += 1
                }
            }
        } else {
            {
                let mutable i = 1
                while i < n {
                    let f2 = (nil as Nat).add(f1, f0)
                    (f0, f1) = (f1, f2)
                    i += 1
                }
            }
        }
    }
    return f1
}

let tests: [struct { n: integer, want: string }] = [
    struct { n: integer, want: string } { n: 0, want: "0" },
    struct { n: integer, want: string } { n: 1, want: "1" },
    struct { n: integer, want: string } { n: 2, want: "1" },
    struct { n: integer, want: string } { n: 3, want: "2" },
    struct { n: integer, want: string } { n: 4, want: "3" },
    struct { n: integer, want: string } { n: 5, want: "5" },
    struct { n: integer, want: string } { n: 6, want: "8" },
    struct { n: integer, want: string } { n: 7, want: "13" },
    struct { n: integer, want: string } { n: 8, want: "21" },
    struct { n: integer, want: string } { n: 9, want: "34" },
    struct { n: integer, want: string } { n: 10, want: "55" },
    struct { n: integer, want: string } { n: 100, want: "354224848179261915075" },
    struct { n: integer, want: string } { n: 1000, want: "43466557686937456435688527675040625802564660517371780402481729089536555417949051890403879840079255169295922593080322634775209689623239873322471161642996440906533187938298969649928516003704476137795166849228875" }
]

function test(half: boolean, opt: boolean) {
    for test in tests {
        let got = fibo(test.n, half, opt).string()
        if got != test.want {
            fmt::printf("error: got std fibo(%d) = %s; want %s\n", test.n, got, test.want)
            os::exit(1)
        }
    }
}

function self_test() {
    if W != 32 and W != 64 {
        fmt::printf("error: unexpected wordsize %d", W)
        os::exit(1)
    }
    {
        let mutable i = 0
        while i < 4 {
            test(i & 2 == 0, i & 1 != 0)
            i += 1
        }
    }
}

function do_fibo(n: integer) {
    let start = time::now()
    let f = fibo(n, *half, *opt)
    let t = time::since(start)
    fmt::printf("fibo(%d) = %s (%d bits, %s)\n", n, f, f.bitlen(), t)
}

function bench_fibo(b: &testing::B, n: integer, half: boolean, opt: boolean) {
    {
        let mutable i = 0
        while i < b.n {
            fibo(n, half, opt)
            i += 1
        }
    }
}

function do_bench(half: boolean, opt: boolean) {
    let mutable w = tabwriter::new_writer(os::stdout, 0, 8, 2, ' ', tabwriter::ALIGN_RIGHT)
    fmt::fprintf(w, "wordsize = %d, half = %v, opt = %v\n", W, half, opt)
    fmt::fprintf(w, "n\talloc count\talloc bytes\tns/op\ttime/op\t\n")
    {
        let mutable n = 1
        while n <= 1e6 {
            let res = testing::benchmark(function(b: &testing::B) {
                bench_fibo(b, n, half, opt)
            })
            fmt::fprintf(w, "%d\t%d\t%d\t%d\t%s\t\n", n, res.allocs_per_op(), res.alloced_bytes_per_op(), res.ns_per_op(), res.ns_per_op() as time::Duration)
            n *= 10
        }
    }
    fmt::fprintln(w)
    w.flush()
}

function main() {
    self_test()
    flag::parse()
    {
        let args = flag::args()
        if args.length() > 0 {
            fmt::printf("half = %v, opt = %v, wordsize = %d bits\n", *half, *opt, W)
            for arg in args {
                let (n, err) = strconv::atoi(arg)
                if err != nil or n < 0 {
                    fmt::println("invalid argument", arg)
                    continue
                }
                do_fibo(n)
            }
            return
        }
    }
    if *bench {
        {
            let mutable i = 0
            while i < 4 {
                do_bench(i & 2 == 0, i & 1 != 0)
                i += 1
            }
        }
    }
}

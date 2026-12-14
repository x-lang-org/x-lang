// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test concurrency primitives: classical inefficient concurrent prime sieve.
// Generate primes up to 100 using channels, checking the results.
// This sieve consists of a linear chain of divisibility filters,
// equivalent to trial-dividing each n by all primes p ≤ n.

// X 0.0.1 — test/chan/sieve1.x
module main

// Send the sequence 2, 3, 4, ... to channel 'ch'.
export function generate(ch: Channel<integer>) {
    {
        let mutable i = 2
        loop {
            ch.send(i)
            i += 1
        }
    }
}

// Copy the values from channel 'in' to channel 'out',
// removing those divisible by 'prime'.
export function filter(in: Channel<integer>, out: Channel<integer>, prime: integer) {
    for i in in {
        if i % prime != 0 {
            out.send(i)
        }
    }
}

// The prime sieve: Daisy-chain Filter processes together.
export function sieve(primes: Channel<integer>) {
    let mutable ch = Channel<integer>::new()
    concurrently { generate(ch) }
    loop {
        let prime = ch.receive()
        primes.send(prime)
        let ch1 = Channel<integer>::new()
        concurrently { filter(ch, ch1, prime) }
        ch = ch1
    }
}

function main() {
    let primes = Channel<integer>::new()
    concurrently { sieve(primes) }
    let a = [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43, 47, 53, 59, 61, 67, 71, 73, 79, 83, 89, 97]
    {
        let mutable i = 0
        while i < a.length() {
            {
                let x = primes.receive()
                if x != a[i] {
                    println(x, " != ", a[i])
                    panic("fail")
                }
            }
            i += 1
        }
    }
}

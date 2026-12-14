// build
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test basic concurrency: the classic prime sieve.
// Do not run - loops forever.

// X 0.0.1 — test/sieve.x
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
    loop {
        let i = in.receive()
        if i % prime != 0 {
            out.send(i)
        }
    }
}

// The prime sieve: Daisy-chain Filter processes together.
export function sieve() {
    let mutable ch = Channel<integer>::new()
    concurrently { generate(ch) }
    loop {
        let prime = ch.receive()
        print(prime, "\n")
        let ch1 = Channel<integer>::new()
        concurrently { filter(ch, ch1, prime) }
        ch = ch1
    }
}

function main() {
    sieve()
}

// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test concurrency primitives: prime sieve of Eratosthenes.
// Generate primes up to 100 using channels, checking the results.
// This sieve is Eratosthenesque and only considers odd candidates.
// See discussion at <http://blog.onideas.ws/eratosthenes.go>.

// X 0.0.1 — test/chan/sieve2.x
module main

import container.heap
import container.ring

// Return a chan of odd numbers, starting from 5.
function odds() -> Channel<integer> {
    let out = Channel<integer>::new(50)
    concurrently { function() {
        let mutable n = 5
        loop {
            out.send(n)
            n += 2
        }
    }() }
    return out
}

// Return a chan of odd multiples of the prime number p, starting from p*p.
function multiples(p: integer) -> Channel<integer> {
    let out = Channel<integer>::new(10)
    concurrently { function() {
        let mutable n = p * p
        loop {
            out.send(n)
            n += 2 * p
        }
    }() }
    return out
}

export struct PeekCh {
    head: integer,
    ch: Channel<integer>,
}

// Heap of PeekCh, sorting by head values, satisfies Heap interface.
export type PeekChHeap = [&PeekCh]

export function (h: &PeekChHeap).less(i: integer, j: integer) -> boolean {
    return (*h)[i].head < (*h)[j].head
}

export function (mutable h: &PeekChHeap).swap(i: integer, j: integer) {
    ((*h)[i], (*h)[j]) = ((*h)[j], (*h)[i])
}

export function (h: &PeekChHeap).len() -> integer {
    return (*h).length()
}

export function (mutable h: &PeekChHeap).pop() -> any {
    let mutable v: any = nil
    (*h, v) = ((*h)[..<h.len() - 1], (*h)[h.len() - 1])
    return v
}

export function (mutable h: &PeekChHeap).push(v: any) {
    *h = (*h).appending(assert_as<&PeekCh>(v))
}

// Return a channel to serve as a sending proxy to 'out'.
// Use a task to receive values from 'out' and store them
// in an expanding buffer, so that sending to 'out' never blocks.
function sendproxy(out: Channel<integer>) -> Channel<integer> {
    let proxy = Channel<integer>::new(10)
    concurrently { function() {
        let mutable n = 16
        let mutable first = ring::new(n)
        let mutable last = first
        let mutable c: Channel<integer> = nil
        let mutable e: integer = 0
        loop {
            c = out
            if first == last {
                c = nil
            } else {
                e = assert_as<integer>(first.value)
            }
            wait race {
                e = proxy.receive() => {
                    last.value = e
                    if last.next() == first {
                        last.link(ring::new(n))
                        n *= 2
                    }
                    last = last.next()
                }
                c.send(e) => {
                    first = first.next()
                }
            }
        }
    }() }
    return proxy
}

// Return a chan int of primes.
export function sieve() -> Channel<integer> {
    let out = Channel<integer>::new(10)
    out.send(2)
    out.send(3)
    let composites = Channel<integer>::new(50)
    let primes = Channel<integer>::new(10)
    primes.send(3)
    concurrently { function() {
        let mutable h: PeekChHeap = nil
        let mutable min = 15
        loop {
            let m = multiples(primes.receive())
            let head = m.receive()
            while min < head {
                composites.send(min)
                let mutable minchan = assert_as<&PeekCh>(heap::pop(&h))
                min = minchan.head
                minchan.head = minchan.ch.receive()
                heap::push(&h, minchan)
            }
            while min == head {
                let mutable minchan = assert_as<&PeekCh>(heap::pop(&h))
                min = minchan.head
                minchan.head = minchan.ch.receive()
                heap::push(&h, minchan)
            }
            composites.send(head)
            heap::push(&h, &PeekCh { head: m.receive(), ch: m })
        }
    }() }
    concurrently { function() {
        let primes = sendproxy(primes)
        let candidates = odds()
        let mutable p = candidates.receive()
        loop {
            let c = composites.receive()
            while p < c {
                primes.send(p)
                out.send(p)
                p = candidates.receive()
            }
            if p == c {
                p = candidates.receive()
            }
        }
    }() }
    return out
}

function main() {
    let primes = sieve()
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

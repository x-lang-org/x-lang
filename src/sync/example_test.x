// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/example_test.go
module sync_test

import fmt
import os
import sync
import unsafe as _

struct HttpPkg {}

export function (HttpPkg).get(url: string) {
}

let mutable http: HttpPkg

//go:linkname example_wait_group sync.ExampleWaitGroup
// This example fetches several URLs concurrently,
// using a WaitGroup to block until all the fetches are complete.
export function example_wait_group() {
    let mutable wg = sync::WaitGroup {}
    let urls = ["http://www.golang.org/", "http://www.google.com/", "http://www.example.com/"]
    for url in urls {
        wg.go(function() {
            http.get(url)
        })
    }
    wg.wait()
}

//go:linkname example_wait_group_add_and_done sync.ExampleWaitGroup_addAndDone
// This example is equivalent to the main example, but uses Add/Done
// instead of Go.
export function example_wait_group_add_and_done() {
    let mutable wg = sync::WaitGroup {}
    let urls = ["http://www.golang.org/", "http://www.google.com/", "http://www.example.com/"]
    for url in urls {
        wg.add(1)
        concurrently { function(url: string) {
            defer wg.done()
            http.get(url)
        }(url) }
    }
    wg.wait()
}

//go:linkname example_once sync.ExampleOnce
export function example_once() {
    let mutable once = sync::Once {}
    let once_body = function() {
        fmt::println("Only once")
    }
    let done = Channel<boolean>::new()
    for _ in 0..<10 {
        concurrently { function() {
            once.do(once_body)
            done.send(true)
        }() }
    }
    for _ in 0..<10 {
        done.receive()
    }
}

//go:linkname example_once_value sync.ExampleOnceValue
// This example uses OnceValue to perform an "expensive" computation just once,
// even when used concurrently.
export function example_once_value() {
    let once = sync::once_value(function() -> integer {
        let mutable sum = 0
        for i in 0..<1000 {
            sum += i
        }
        fmt::println("Computed once:", sum)
        return sum
    })
    let done = Channel<boolean>::new()
    for _ in 0..<10 {
        concurrently { function() {
            const WANT = 499500
            let got = once()
            if got != WANT {
                fmt::println("want", WANT, "got", got)
            }
            done.send(true)
        }() }
    }
    for _ in 0..<10 {
        done.receive()
    }
}

//go:linkname example_once_values sync.ExampleOnceValues
// This example uses OnceValues to read a file just once.
export function example_once_values() {
    let once = sync::once_values(function() -> ([byte], Error) {
        fmt::println("Reading file once")
        return os::read_file("example_test.go")
    })
    let done = Channel<boolean>::new()
    for _ in 0..<10 {
        concurrently { function() {
            let (data, err) = once()
            if err != nil {
                fmt::println("error:", err)
            }
            _ = data
            done.send(true)
        }() }
    }
    for _ in 0..<10 {
        done.receive()
    }
}

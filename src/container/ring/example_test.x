// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/container/ring/example_test.go
module ring_test

import container.ring
import fmt

export function example_ring_len() {
    let mutable r = ring::new(4)
    fmt::println(r.len())
}

export function example_ring_next() {
    let mutable r = ring::new(5)
    let n = r.len()
    {
        let mutable i = 0
        while i < n {
            r.value = i
            r = r.next()
            i += 1
        }
    }
    {
        let mutable j = 0
        while j < n {
            fmt::println(r.value)
            r = r.next()
            j += 1
        }
    }
}

export function example_ring_prev() {
    let mutable r = ring::new(5)
    let n = r.len()
    {
        let mutable i = 0
        while i < n {
            r.value = i
            r = r.next()
            i += 1
        }
    }
    {
        let mutable j = 0
        while j < n {
            r = r.prev()
            fmt::println(r.value)
            j += 1
        }
    }
}

export function example_ring_do() {
    let mutable r = ring::new(5)
    let n = r.len()
    {
        let mutable i = 0
        while i < n {
            r.value = i
            r = r.next()
            i += 1
        }
    }
    r.do(function(p: any) {
        fmt::println(assert_as<integer>(p))
    })
}

export function example_ring_move() {
    let mutable r = ring::new(5)
    let n = r.len()
    {
        let mutable i = 0
        while i < n {
            r.value = i
            r = r.next()
            i += 1
        }
    }
    r = r.move(3)
    r.do(function(p: any) {
        fmt::println(assert_as<integer>(p))
    })
}

export function example_ring_link() {
    let mutable r = ring::new(2)
    let mutable s = ring::new(2)
    let lr = r.len()
    let ls = s.len()
    {
        let mutable i = 0
        while i < lr {
            r.value = 0
            r = r.next()
            i += 1
        }
    }
    {
        let mutable j = 0
        while j < ls {
            s.value = 1
            s = s.next()
            j += 1
        }
    }
    let mutable rs = r.link(s)
    rs.do(function(p: any) {
        fmt::println(assert_as<integer>(p))
    })
}

export function example_ring_unlink() {
    let mutable r = ring::new(6)
    let n = r.len()
    {
        let mutable i = 0
        while i < n {
            r.value = i
            r = r.next()
            i += 1
        }
    }
    r.unlink(3)
    r.do(function(p: any) {
        fmt::println(assert_as<integer>(p))
    })
}

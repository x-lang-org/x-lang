// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue16870.x
module main

import log
import reflect

function test(got: any, want: any) {
    if not reflect::deep_equal(got, want) {
        log::fatalf("got %v, want %v", got, want)
    }
}

function main() {
    let mutable i: integer = 0
    let mutable ip: &integer = nil
    let mutable ok: any = nil
    let c = Channel<integer>::new(1)
    let c2 = Channel<integer>::new()
    c.send(42)
    (i, ok) = c.receive()
    test(i, 42)
    test(ok, true)
    c.send(42)
    (_, ok) = c.receive()
    test(ok, true)
    c.send(42)
    wait race {
        (i, ok) = c.receive() => {
            test(i, 42)
            test(ok, true)
        }
    }
    c.send(42)
    wait race {
        (_, ok) = c.receive() => {
            test(ok, true)
        }
    }
    c.send(42)
    wait race {
        (i, ok) = c.receive() => {
            test(i, 42)
            test(ok, true)
        }
        _ => {
            log::fatal("bad select")
        }
    }
    c.send(42)
    wait race {
        (_, ok) = c.receive() => {
            test(ok, true)
        }
        _ => {
            log::fatal("bad select")
        }
    }
    c.send(42)
    wait race {
        (i, ok) = c.receive() => {
            test(i, 42)
            test(ok, true)
        }
        c2.receive() => {
            log::fatal("bad select")
        }
    }
    c.send(42)
    wait race {
        (_, ok) = c.receive() => {
            test(ok, true)
        }
        c2.receive() => {
            log::fatal("bad select")
        }
    }
    c.close()
    (i, ok) = c.receive()
    test(i, 0)
    test(ok, false)
    (_, ok) = c.receive()
    test(ok, false)
    let mutable m = ({integer: integer})::new()
    (i, ok) = m[0]
    test(i, 0)
    test(ok, false)
    (_, ok) = m[0]
    test(ok, false)
    m[0] = 42
    (i, ok) = m[0]
    test(i, 42)
    test(ok, true)
    (_, ok) = m[0]
    test(ok, true)
    let mutable u: any = nil
    (i, ok) = try_as<integer>(u)
    test(i, 0)
    test(ok, false)
    (ip, ok) = try_as<&integer>(u)
    test(ip, nil as &integer)
    test(ok, false)
    (_, ok) = try_as<integer>(u)
    test(ok, false)
    u = 42
    (i, ok) = try_as<integer>(u)
    test(i, 42)
    test(ok, true)
    (_, ok) = try_as<integer>(u)
    test(ok, true)
    u = &i
    (ip, ok) = try_as<&integer>(u)
    test(ip, &i)
    test(ok, true)
    (_, ok) = try_as<&integer>(u)
    test(ok, true)
}

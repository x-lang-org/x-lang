// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/base/limit.go
module base

import fmt
import internal.godebug
import runtime
import strconv
import sync

export let mutable net_limit_godebug = godebug::new("#cmdgonetlimit")

// net_limit returns the limit on concurrent network operations
// configured by GODEBUG=cmdgonetlimit, if any.
// A limit of 0 (indicated by 0, true) means that network operations should not
// be allowed.
export function net_limit() -> (integer, boolean) {
    net_limit_once.do(function() {
        let s = net_limit_godebug.value()
        if s == "" {
            return
        }
        let (n, err) = strconv::atoi(s)
        if err != nil {
            fatalf("invalid %s: %v", net_limit_godebug.name(), err)
        }
        if n < 0 {
            return
        }
        net_limit_sem = Channel<struct {}>::new(n)
    })
    return (net_limit_sem.capacity(), net_limit_sem != nil)
}

// acquire_net acquires a semaphore token for a network operation.
export function acquire_net() -> (() -> unit, Error) {
    let mutable has_token = false
    {
        let (n, ok) = net_limit()
        if ok {
            if n == 0 {
                return (nil, fmt::errorf("network disabled by %v=%v", net_limit_godebug.name(), net_limit_godebug.value()))
            }
            net_limit_sem.send(struct {})
            has_token = true
        }
    }
    let mutable checker = &NetTokenChecker {}
    let cleanup = runtime::add_cleanup(checker, function(_: integer) {
        panic("internal error: net token acquired but not released")
    }, 0)
    return (function() {
        if checker.released {
            panic("internal error: net token released twice")
        }
        checker.released = true
        if has_token {
            net_limit_sem.receive()
        }
        cleanup.stop()
        runtime::keep_alive(checker)
    }, nil)
}

let mutable net_limit_once = sync::Once {}

let mutable net_limit_sem: Channel<struct {}> = nil

struct NetTokenChecker {
    released: boolean,
    unused_avoid_tiny_allocator: string,
}

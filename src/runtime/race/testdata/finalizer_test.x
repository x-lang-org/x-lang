// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import runtime
import sync
import testing
import time
import unsafe

export function test_no_race_fin(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new()
    concurrently { function() {
            let mutable x = new(string)
            runtime::set_finalizer(x, function(mutable x_1: &string) {
                *x_1 = "foo"
            })
            *x = "bar"
            c.send(true)
        }() }
    c.receive()
    runtime::gc()
    time::sleep(100 * time::MILLISECOND)
}

let mutable fin_var: struct { export sync::Mutex, cnt: integer }

export function test_no_race_fin_global(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new()
    concurrently { function() {
            let mutable x = new(string)
            runtime::set_finalizer(x, function(mutable x_1: &string) {
                fin_var.lock()
                fin_var.cnt += 1
                fin_var.unlock()
            })
            c.send(true)
        }() }
    c.receive()
    runtime::gc()
    time::sleep(100 * time::MILLISECOND)
    fin_var.lock()
    fin_var.cnt += 1
    fin_var.unlock()
}

export function test_race_fin(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new()
    let mutable y = 0
    _ = y
    concurrently { function() {
            let mutable x = new(string)
            runtime::set_finalizer(x, function(mutable x_1: &string) {
                y = 42
            })
            c.send(true)
        }() }
    c.receive()
    runtime::gc()
    time::sleep(100 * time::MILLISECOND)
    y = 66
}

export function test_no_race_cleanup(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new()
    concurrently { function() {
            let mutable x = new(string)
            let mutable y = new(string)
            runtime::add_cleanup(x, function(mutable y_1: &string) {
                *y_1 = "foo"
            }, y)
            *y = "bar"
            runtime::keep_alive(x)
            c.send(true)
        }() }
    c.receive()
    runtime::gc()
    time::sleep(100 * time::MILLISECOND)
}

export function test_race_between_cleanups(mutable t: &testing::T) {
    struct T {
        v: integer,
        p: unsafe::Pointer,
    }
    let mutable shared_var = new(integer)
    let mutable v0 = &T {}
    let mutable v1 = &T {}
    let mutable cleanup = function(mutable x: integer) {
        *shared_var = x
    }
    runtime::add_cleanup(v0, cleanup, 0)
    runtime::add_cleanup(v1, cleanup, 0)
    v0 = nil
    v1 = nil
    runtime::gc()
    time::sleep(100 * time::MILLISECOND)
}

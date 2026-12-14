// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/debug/heapdump_test.go
module debug_test

import os
import runtime
import runtime.debug as .
import testing

export function test_write_heap_dump_nonempty(mutable t: &testing::T) {
    if runtime::GOOS == "js" {
        t.common.skipf("WriteHeapDump is not available on %s.", runtime::GOOS)
    }
    let (mutable f, mutable err) = os::create_temp("", "heapdumptest")
    if err != nil {
        t.common.fatalf("TempFile failed: %v", err)
    }
    defer os::remove(f.name())
    defer f.close()
    write_heap_dump(f.fd())
    let mutable fi: os::FileInfo = nil
    (fi, err) = f.stat()
    if err != nil {
        t.common.fatalf("Stat failed: %v", err)
    }
    const MIN_SIZE = 1
    {
        let size = fi.size()
        if size < MIN_SIZE {
            t.common.fatalf("Heap dump size %d bytes, expected at least %d bytes", size, MIN_SIZE)
        }
    }
}

export struct Obj {
    x: integer,
    y: integer,
}

function objfin(x: &Obj) {
}

export function test_write_heap_dump_finalizers(mutable t: &testing::T) {
    if runtime::GOOS == "js" {
        t.common.skipf("WriteHeapDump is not available on %s.", runtime::GOOS)
    }
    let (mutable f, err) = os::create_temp("", "heapdumptest")
    if err != nil {
        t.common.fatalf("TempFile failed: %v", err)
    }
    defer os::remove(f.name())
    defer f.close()
    println("allocating objects")
    let x = &Obj {}
    runtime::set_finalizer(x, objfin)
    let y = &Obj {}
    runtime::set_finalizer(y, objfin)
    println("starting gc")
    runtime::gc()
    println("starting dump")
    write_heap_dump(f.fd())
    println("done dump")
}

export struct G<T> {}

export interface I {
    function m()
}

//go:noinline
export function (g: G<T>).m() {
}

let dummy: I = G<integer> {}

let dummy2: I = G<G<integer>> {}

export function test_write_heap_dump_type_name(mutable t: &testing::T) {
    if runtime::GOOS == "js" {
        t.common.skipf("WriteHeapDump is not available on %s.", runtime::GOOS)
    }
    let (mutable f, err) = os::create_temp("", "heapdumptest")
    if err != nil {
        t.common.fatalf("TempFile failed: %v", err)
    }
    defer os::remove(f.name())
    defer f.close()
    write_heap_dump(f.fd())
    dummy.m()
    dummy2.m()
}

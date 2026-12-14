// buildrun -t 10  -gcflags=-d=ssa/insert_resched_checks/on,ssa/check/on
//x:build !nacl && !js && disabled_see_issue_18589
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test is disabled because it flakes when run in all.bash
// on some platforms, but is useful standalone to verify
// that rescheduling checks are working (and we may wish
// to investigate the flake, since it suggests that the
// loop rescheduling check may not work right on those
// platforms).
// This checks to see that call-free infinite loops do not
// block garbage collection.  IF YOU RUN IT STANDALONE without
// -gcflags=-d=ssa/insert_resched_checks/on in a not-experimental
// build, it should hang.

// X 0.0.1 — test/fixedbugs/issue10958.x
module main

import runtime

let mutable someglobal1: integer

let mutable someglobal2: integer

let mutable someglobal3: integer

//x:noinline
function f() {
}

function standinacorner1() {
    while someglobal1 & 1 == 0 {
        someglobal1 += 1
        someglobal1 += 1
    }
}

function standinacorner2(i: integer) {
    if i != 0 {
        jump 'midloop
    }
    label 'loop:
    if someglobal2 & 1 != 0 {
        jump 'done
    }
    someglobal2 += 1
    label 'midloop:
    someglobal2 += 1
    jump 'loop
    label 'done:
    return
}

function standinacorner3() {
    while someglobal3 & 1 == 0 {
        if someglobal3 & 2 != 0 {
            while someglobal3 & 3 == 2 {
                someglobal3 += 1
                someglobal3 += 1
                someglobal3 += 1
                someglobal3 += 1
            }
        }
        someglobal3 += 1
        someglobal3 += 1
        someglobal3 += 1
        someglobal3 += 1
    }
}

function main() {
    concurrently { standinacorner1() }
    concurrently { standinacorner2(0) }
    concurrently { standinacorner3() }
    while someglobal1 == 0 {
        runtime::gosched()
    }
    while someglobal2 == 0 {
        runtime::gosched()
    }
    while someglobal3 == 0 {
        runtime::gosched()
    }
    runtime::gc()
}

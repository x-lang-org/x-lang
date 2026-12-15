// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// these tests rely on inspecting freed memory, so they
// can't be run under any of the memory validating modes.
// TODO: figure out just which test violate which condition
// and split this file out by individual test cases.
// There could be some value to running some of these
// under validation
//x:build goexperiment.runtimesecret && (arm64 || amd64) && linux && !race && !asan && !msan

// X 0.0.3 — src/runtime/secret/secret_test.x
module secret

import encoding.hex
import runtime
import strings
import testing
import time
import unsafe
import weak

type SecretType = int64

const SECRET_VALUE = 0x53c237_53c237

// S is a type that might have some secrets in it.
export type S = [SecretType; 100]

//x:linkname make_s runtime/secret.makeS
// make_s makes an S with secrets in it.
//x:noinline
function make_s() -> S {
    let mutable s: S = S::zero()
    for i in 0..<s.length() {
        s[i] = SECRET_VALUE
    }
    return s
}

//x:linkname heap_s runtime/secret.heapS
// heap_s allocates an S on the heap with secrets in it.
//x:noinline
function heap_s() -> &S {
    let mutable s = make_s()
    return &s
}

//x:linkname heap_s_tiny runtime/secret.heapSTiny
// for the tiny allocator
//x:noinline
function heap_s_tiny() -> &SecretType {
    let s = function(v: SecretType) -> &SecretType {
        return &v
    }(SECRET_VALUE as SecretType)
    return s
}

//x:linkname test_heap runtime/secret.TestHeap
// Test that when we allocate inside secret.Do, the resulting
// allocations are zeroed by the garbage collector when they
// are freed.
// See runtime/mheap.go:freeSpecial.
export function test_heap(t: &testing::T) {
    let mutable addr: uintptr = 0
    let mutable p = weak::Pointer<S> {}
    do(function() {
        let sp = heap_s()
        addr = sp as unsafe::Pointer as uintptr
        p = weak::make(sp)
    })
    wait_collected(t, p)
    check_range_for_secret(t, addr, addr + unsafe::sizeof(S::zero()))
    check_stack_for_secret(t)
}

//x:linkname test_heap_tiny runtime/secret.TestHeapTiny
export function test_heap_tiny(t: &testing::T) {
    let mutable addr: uintptr = 0
    let mutable p = weak::Pointer<SecretType> {}
    do(function() {
        let sp = heap_s_tiny()
        addr = sp as unsafe::Pointer as uintptr
        p = weak::make(sp)
    })
    wait_collected(t, p)
    check_range_for_secret(t, addr, addr + unsafe::sizeof(0 as SecretType))
    check_stack_for_secret(t)
}

//x:linkname test_stack runtime/secret.TestStack
// Test that when we return from secret.Do, we zero the stack used
// by the argument to secret.Do.
// See runtime/secret.go:secret_dec.
export function test_stack(t: &testing::T) {
    check_stack_for_secret(t)
    do(function() {
        let mutable s = make_s()
        use(&s)
    })
    check_stack_for_secret(t)
}

//x:noinline
function use(s: &S) {
}

//x:linkname test_stack_copy runtime/secret.TestStackCopy
// Test that when we copy a stack, we zero the old one.
// See runtime/stack.go:copystack.
export function test_stack_copy(t: &testing::T) {
    check_stack_for_secret(t)
    let mutable lo: uintptr = 0
    let mutable hi: uintptr = 0
    do(function() {
        let mutable s = make_s()
        use(&s)
        (lo, hi) = get_stack()
        grow_stack()
    })
    check_range_for_secret(t, lo, hi)
    check_stack_for_secret(t)
}

//x:linkname grow_stack runtime/secret.growStack
function grow_stack() {
    grow_stack1(1000)
}

//x:linkname grow_stack1 runtime/secret.growStack1
function grow_stack1(n: integer) {
    if n == 0 {
        return
    }
    grow_stack1(n - 1)
}

//x:linkname test_panic runtime/secret.TestPanic
export function test_panic(mutable t: &testing::T) {
    check_stack_for_secret(t)
    defer function() {
        check_stack_for_secret(t)
        let p = recover()
        if p == nil {
            t.errorf("panic squashed")
            return
        }
        let mutable e: Error = nil
        let mutable ok: boolean = false
        {
            (e, ok) = try_as<Error>(p)
            if not ok {
                t.errorf("panic not an error")
            }
        }
        if not strings::contains(e.error(), "divide by zero") {
            t.errorf("panic not a divide by zero error: %s", e.error())
        }
        let pcs: [uintptr; 10] = ([uintptr; 10])::zero()
        let n = runtime::callers(0, pcs[..])
        let mutable frames = runtime::callers_frames(pcs[..<n])
        loop {
            let (frame, more) = frames.next()
            if strings::contains(frame.function, "dividePanic") {
                t.errorf("secret function in traceback")
            }
            if not more {
                break
            }
        }
    }()
    do(divide_panic)
}

//x:linkname divide_panic runtime/secret.dividePanic
function divide_panic() {
    let mutable s = make_s()
    use(&s)
    _ = 8 / zero
}

let mutable zero: integer

//x:linkname test_go_exit runtime/secret.TestGoExit
export function test_go_exit(mutable t: &testing::T) {
    check_stack_for_secret(t)
    let c = Channel<uintptr>::new(2)
    concurrently { function() {
        defer function() {
            let (lo, hi) = get_stack()
            c.send(lo)
            c.send(hi)
        }()
        do(function() {
            let mutable s = make_s()
            use(&s)
            load_registers((&s) as unsafe::Pointer)
            runtime::goexit()
        })
        t.errorf("goexit didn't happen")
    }() }
    let lo = c.receive()
    let hi = c.receive()
    time::sleep(1 * time::MILLISECOND)
    check_range_for_secret(t, lo, hi)
    let mutable spill_area: [SecretType; 64] = ([SecretType; 64])::zero()
    let n = spill_registers((&spill_area) as unsafe::Pointer)
    if n > unsafe::sizeof(spill_area) {
        t.fatalf("spill area overrun %d\n", n)
    }
    for (i, v) in spill_area {
        if v == SECRET_VALUE {
            t.errorf("secret found in spill slot %d", i)
        }
    }
}

//x:linkname check_stack_for_secret runtime/secret.checkStackForSecret
function check_stack_for_secret(mutable t: &testing::T) {
    t.helper()
    let (lo, hi) = get_stack()
    check_range_for_secret(t, lo, hi)
}

//x:linkname check_range_for_secret runtime/secret.checkRangeForSecret
function check_range_for_secret(mutable t: &testing::T, lo: uintptr, hi: uintptr) {
    t.helper()
    let mutable found = false
    {
        let mutable p = lo
        while p < hi {
            let v = *(p as unsafe::Pointer as &SecretType)
            if v == SECRET_VALUE {
                found = true
                t.errorf("secret found in [%x,%x] at %x", lo, hi, p)
            }
            p += unsafe::sizeof(0 as SecretType)
        }
    }
    if found {
        let s = unsafe::slice(lo as unsafe::Pointer as &byte, hi - lo)
        t.logf("%s", hex::dump(s))
    }
}

function wait_collected<P>(mutable t: &testing::T, ptr: weak::Pointer<P>) {
    t.helper()
    let mutable i = 0
    while ptr.value() != nil {
        runtime::gc()
        i += 1
        if i > 20 {
            t.errorf("value was never collected")
        }
    }
    t.logf("number of cycles until collection: %d", i)
}

//x:linkname test_registers runtime/secret.TestRegisters
export function test_registers(mutable t: &testing::T) {
    do(function() {
        let mutable s = make_s()
        load_registers((&s) as unsafe::Pointer)
    })
    let mutable spill_area: [SecretType; 64] = ([SecretType; 64])::zero()
    let n = spill_registers((&spill_area) as unsafe::Pointer)
    if n > unsafe::sizeof(spill_area) {
        t.fatalf("spill area overrun %d\n", n)
    }
    for (i, v) in spill_area {
        if v == SECRET_VALUE {
            t.errorf("secret found in spill slot %d", i)
        }
    }
}

//x:linkname test_secret_inheritance runtime/secret.TestSecretInheritance
export function test_secret_inheritance(mutable t: &testing::T) {
    let ch = Channel<boolean>::new(2)
    do(function() {
        ch.send(enabled())
        concurrently { function() {
            ch.send(enabled())
            ch.close()
        }() }
    })
    for enabled_1 in ch {
        if not enabled_1 {
            t.error("secret mode not enabled for child goroutine")
        }
    }
}

//x:linkname test_signal_stacks runtime/secret.TestSignalStacks
export function test_signal_stacks(t: &testing::T) {
    do(function() {
        let mutable s = make_s()
        load_registers((&s) as unsafe::Pointer)
        function() {
            defer function() {
                let x = recover()
                if x == nil {
                    panic("did not get panic")
                }
            }()
            let mutable p: &integer = nil
            *p = 20
        }()
    })
    runtime::gc()
    let mutable stk = ([Stack])::with_capacity(100)
    stk = append_signal_stacks(stk)
    for s in stk {
        check_range_for_secret(t, s.lo, s.hi)
    }
}

//x:linkname get_stack runtime/secret.getStack
// hooks into the runtime
extern function get_stack() -> (uintptr, uintptr)

// Stack is a copy of runtime.stack for testing export.
// Fields must match.
struct Stack {
    lo: uintptr,
    hi: uintptr,
}

//x:linkname append_signal_stacks runtime/secret.appendSignalStacks
extern function append_signal_stacks(_: [Stack]) -> [Stack]

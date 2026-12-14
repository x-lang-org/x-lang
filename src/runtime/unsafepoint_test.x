// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/unsafepoint_test.go
module runtime_test

import internal.abi
import internal.testenv
import os
import os.exec
import reflect
import regexp
import runtime
import strconv
import strings
import testing
import unsafe

//go:linkname set_global_pointer runtime.setGlobalPointer
// This is the function we'll be testing.
// It has a simple write barrier in it.
function set_global_pointer() {
    global_pointer = nil
}

//go:linkname global_pointer runtime.globalPointer
let mutable global_pointer: &integer

//go:linkname test_unsafe_point runtime.TestUnsafePoint
export function test_unsafe_point(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    when runtime::GOARCH is {
        "amd64" | "arm64" => {
        }
        _ => {
            t.skipf("test not enabled for %s", runtime::GOARCH)
        }
    }
    let mutable f = runtime::func_for_pc(reflect::value_of(set_global_pointer).pointer())
    let mutable cmd = exec::command(testenv::go_tool_path(t), "tool", "objdump", "-s", "setGlobalPointer", os::args[0])
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.fatalf("can't objdump %v:\n%s", err, out)
    }
    let lines = strings::split(out as string, "\n")[1..]
    let mutable entry: uint64 = 0
    let mutable started_wb: boolean = false
    let mutable done_wb: boolean = false
    let mutable instruction_count = 0
    let mutable unsafe_count = 0
    for line in lines {
        line = strings::trim_space(line)
        t.logf("%s", line)
        let parts = strings::fields(line)
        if parts.length() < 4 {
            continue
        }
        if not strings::has_prefix(parts[0], "unsafepoint_test.go:") {
            continue
        }
        let (pc, err) = strconv::parse_uint(parts[1][2..], 16, 64)
        if err != nil {
            t.fatalf("can't parse pc %s: %v", parts[1], err)
        }
        if entry == 0 {
            entry = pc
        }
        let unsafe = runtime::unsafe_point(f.entry() + ((pc - entry) as uintptr))
        t.logf("unsafe: %v\n", unsafe)
        instruction_count += 1
        if unsafe {
            unsafe_count += 1
        }
        if started_wb and not done_wb and not unsafe {
            t.errorf("instruction %s must be marked unsafe, but isn't", parts[1])
        }
        when runtime::GOARCH is {
            "arm64" => {
                if parts[3] == "MOVWU" {
                    started_wb = true
                }
                if parts[3] == "MOVD" and parts[4] == "ZR," {
                    done_wb = true
                }
            }
            "amd64" => {
                if parts[3] == "CMPL" {
                    started_wb = true
                }
                if parts[3] == "MOVQ" and parts[4] == "$0x0," {
                    done_wb = true
                }
            }
        }
    }
    if instruction_count == 0 {
        t.errorf("no instructions")
    }
    if unsafe_count == instruction_count {
        t.errorf("no interruptible instructions")
    }
}

// tailCallOuter embeds an interface, so the compiler generates a wrapper for
// the promoted method M. On ppc64 that wrapper ends in a tail call:
// MOVD Rx, CTR
// BR   (CTR)
// runtime.asyncPreempt does not preserve CTR, and its resume sequence leaves
// CTR holding the resume PC, so a task preempted at that branch would
// resume by branching to that very instruction and spin there forever. The
// branch must therefore be marked as an unsafe point. See go.dev/issue/78576.
interface TailCallInner {
    function m() -> integer
}

struct TailCallImpl {}

export function (TailCallImpl).m() -> integer {
    return 42
}

struct TailCallOuter {
    tail_call_inner: TailCallInner,
}

export function (self_recv: TailCallOuter).m() -> integer {
    return self_recv.tail_call_inner.m()
}

//go:linkname tail_call_value runtime.tailCallValue
let mutable tail_call_value: TailCallInner = TailCallOuter { tail_call_inner: TailCallImpl {} }

//go:linkname test_unsafe_point_tail_call runtime.TestUnsafePointTailCall
export function test_unsafe_point_tail_call(mutable t: &testing::T) {
    when runtime::GOARCH is {
        "ppc64" | "ppc64le" => {
        }
        _ => {
            t.skipf("test not enabled for %s", runtime::GOARCH)
        }
    }
    testenv::must_have_exec(t)
    {
        let got = tail_call_value.m()
        if got != 42 {
            t.fatalf("tailCallValue.M() = %d, want 42", got)
        }
    }
    let iface = (&tail_call_value) as unsafe::Pointer as &struct { tab: &abi::ITab, data: unsafe::Pointer }
    let mutable f = runtime::func_for_pc(iface.tab.fun[0])
    if f == nil {
        t.fatal("no func for the tailCallOuter.M wrapper")
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "tool", "objdump", "-s", "^" + regexp::quote_meta(f.name()) + "$", os::args[0])
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.fatalf("can't objdump %v:\n%s", err, out)
    }
    let mutable entry: uint64 = 0
    let mutable branches = 0
    for line in strings::split(out as string, "\n")[1..] {
        let parts = strings::fields(strings::trim_space(line))
        if parts.length() < 4 or not strings::has_prefix(parts[0], "<autogenerated>:") {
            continue
        }
        let (pc, err) = strconv::parse_uint(parts[1][2..], 16, 64)
        if err != nil {
            t.fatalf("can't parse pc %s: %v", parts[1], err)
        }
        if entry == 0 {
            entry = pc
        }
        t.logf("%s", strings::trim_space(line))
        if parts[3] != "BR" or parts[4] != "(CTR)" {
            continue
        }
        branches += 1
        if not runtime::unsafe_point(f.entry() + ((pc - entry) as uintptr)) {
            t.errorf("%s\n\tbranch through CTR must be marked unsafe, but isn't", strings::trim_space(line))
        }
    }
    if branches != 1 {
        t.errorf("found %d branches through CTR in %s, want 1; output:\n%s", branches, f.name(), out)
    }
}

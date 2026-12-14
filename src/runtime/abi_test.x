// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.regabiargs
// This file contains tests specific to making sure the register ABI
// works in a bunch of contexts in the runtime.

// Translated from go1.27.5 src/runtime/abi_test.go
module runtime_test

import internal.abi
import internal.runtime.atomic
import internal.testenv
import os
import os.exec
import runtime
import strings
import testing
import time
import unsafe as _

//go:linkname reg_confirm_run runtime.regConfirmRun
let mutable reg_confirm_run: atomic::Int32

//go:linkname reg_finalizer_pointer runtime.regFinalizerPointer
//go:registerparams
function reg_finalizer_pointer(v: &TintPointer) -> (integer, float32, [byte; 10]) {
    reg_confirm_run.store((*(v.p as &integer)) as int32)
    return (5151, 4.0, ([byte; 10]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 })
}

//go:linkname reg_finalizer_iface runtime.regFinalizerIface
//go:registerparams
function reg_finalizer_iface(v: Tinter) -> (integer, float32, [byte; 10]) {
    reg_confirm_run.store((*((assert_as<&TintPointer>(v)).p as &integer)) as int32)
    return (5151, 4.0, ([byte; 10]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 })
}

// TintPointer has a pointer member to make sure that it isn't allocated by the
// tiny allocator, so we know when its finalizer will run
export struct TintPointer {
    p: &Tint,
}

function (&TintPointer).m() {
}

//go:linkname test_finalizer_register_abi runtime.TestFinalizerRegisterABI
export function test_finalizer_register_abi(mutable t: &testing::T) {
    if os::getenv("TEST_FINALIZER_REGABI") != "1" {
        let mutable cmd = testenv::clean_cmd_env(exec::command(testenv::executable(t), "-test.run=^TestFinalizerRegisterABI$", "-test.v"))
        cmd.env = cmd.env.appending("TEST_FINALIZER_REGABI=1")
        let (out, err) = cmd.combined_output()
        if not strings::contains(out as string, "PASS\n") or err != nil {
            t.fatalf("%s\n(exit status %v)", out as string, err)
        }
        return
    }
    runtime::gc()
    runtime::gc()
    runtime::set_finalizer(&TintPointer {}, function(_: &TintPointer) {
    })
    let mutable success = false
    {
        let mutable i = 0
        while i < 100 {
            if runtime::finalizer_g_asleep() {
                success = true
                break
            }
            time::sleep(20 * time::MILLISECOND)
            i += 1
        }
    }
    if not success {
        t.fatal("finalizer not asleep?")
    }
    let arg_regs_before = runtime::set_int_arg_regs(abi::INT_ARG_REGS)
    defer runtime::set_int_arg_regs(arg_regs_before)
    let mutable tests: [struct { name: string, fin: any, confirm_value: integer }] = [struct { name: string, fin: any, confirm_value: integer } { name: "Pointer", fin: reg_finalizer_pointer, confirm_value: -1 }, struct { name: string, fin: any, confirm_value: integer } { name: "Interface", fin: reg_finalizer_iface, confirm_value: -2 }]
    for i in 0..<tests.length() {
        let test = &tests[i]
        t.run(test.name, function(mutable t: &testing::T) {
            let mutable x = &TintPointer { p: &Tint::zero() }
            *x.p = test.confirm_value as Tint
            runtime::set_finalizer(x, test.fin)
            runtime::keep_alive(x)
            runtime::gc()
            runtime::gc()
            if not runtime::block_until_empty_finalizer_queue(time::SECOND as int64) {
                t.fatal("finalizer failed to execute")
            }
            {
                let got = reg_confirm_run.load() as integer
                if got != test.confirm_value {
                    t.fatalf("wrong finalizer executed? got %d, want %d", got, test.confirm_value)
                }
            }
        })
    }
}

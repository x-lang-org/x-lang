// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (amd64 || arm64 || loong64 || ppc64 || ppc64le) && linux

// Translated from go1.27.5 src/runtime/export_debug_test.go
module runtime

import internal.abi
import internal.stringslite
import unsafe

//go:linkname inject_debug_call runtime.InjectDebugCall
// inject_debug_call injects a debugger call to fn into g. regArgs must
// contain any arguments to fn that are passed in registers, according
// to the internal Go ABI. It may be nil if no arguments are passed in
// registers to fn. args must be a pointer to a valid call frame (including
// arguments and return space) for fn, or nil. tkill must be a function that
// will send SIGTRAP to thread ID tid. gp must be locked to its OS thread and
// running.
// On success, InjectDebugCall returns the panic value of fn or nil.
// If fn did not panic, its results will be available in args.
export function inject_debug_call(gp: &G_inner, mutable fn: any, reg_args: &abi::RegArgs, mutable stack_args: any, tkill: (integer) -> Error, return_on_unsafe_point: boolean) -> (any, Error) {
    if gp.lockedm == 0 {
        return (nil, "goroutine not locked to thread" as PlainError)
    }
    let tid = gp.lockedm.ptr().procid as integer
    if tid == 0 {
        return (nil, "missing tid" as PlainError)
    }
    let mutable f = eface_of(&fn)
    if f.type == nil or f.type.kind() != abi::FUNC {
        return (nil, "fn must be a function" as PlainError)
    }
    let fv = f.data as &Funcval
    let mutable a = eface_of(&stack_args)
    if a.type != nil and a.type.kind() != abi::POINTER {
        return (nil, "args must be a pointer or nil" as PlainError)
    }
    let argp = a.data
    let mutable arg_size: uintptr = 0
    if argp != nil {
        arg_size = (a.type as unsafe::Pointer as &Ptrtype).elem.size_
    }
    let mutable h = &DebugCallHandler {}
    h.gp = gp
    h.mp = gp.lockedm.ptr()
    (h.fv, h.reg_args, h.argp, h.arg_size) = (fv, reg_args, argp, arg_size)
    h.handle_f = h.handle
    defer function() {
        test_sigtrap = nil
    }()
    {
        let mutable i = 0
        loop {
            test_sigtrap = h.inject
            noteclear(&h.done)
            h.err = ""
            {
                let err = tkill(tid)
                if err != nil {
                    return (nil, err)
                }
            }
            notetsleepg(&h.done, -1)
            if h.err != "" {
                when h.err is {
                    "call not at safe point" => {
                        if return_on_unsafe_point {
                            return (nil, h.err)
                        }
                        {
                            if i < 100 {
                                usleep_inner(100)
                                gosched()
                                i += 1
                                continue
                            }
                        }
                    }
                    "retry _Grunnable" | "executing on Go runtime stack" | "call from within the Go runtime" => {
                        if i < 100 {
                            usleep_inner(100)
                            gosched()
                            i += 1
                            continue
                        }
                    }
                }
                return (nil, h.err)
            }
            return (h.panic, nil)
            i += 1
        }
    }
}

struct DebugCallHandler {
    gp: &G_inner,
    mp: &M_inner,
    fv: &Funcval,
    reg_args: &abi::RegArgs,
    argp: unsafe::Pointer,
    arg_size: uintptr,
    panic: any,
    handle_f: (&Siginfo_inner, &Sigctxt, &G_inner) -> boolean,
    err: PlainError,
    done: Note,
    sig_ctxt: SigContext,
}

function (mutable h: &DebugCallHandler).inject(info: &Siginfo_inner, mutable ctxt: &Sigctxt, gp2: &G_inner) -> boolean {
    when h.gp.atomicstatus.load() is {
        GRUNNING => {
            if getg_inner().m != h.mp {
                println("trap on wrong M", getg_inner().m, h.mp)
                return false
            }
            h.save_sig_context(ctxt)
            ctxt.setsigpc(abi::func_pcabi_internal(debug_call_v2) as uint64)
            test_sigtrap = h.handle_f
        }
        GRUNNABLE => {
            h.err = "retry _Grunnable" as PlainError
            notewakeup(&h.done)
        }
        _ => {
            h.err = "goroutine in unexpected state at call inject" as PlainError
            notewakeup(&h.done)
        }
    }
    return true
}

function (mutable h: &DebugCallHandler).handle(info: &Siginfo_inner, mutable ctxt: &Sigctxt, gp2: &G_inner) -> boolean {
    if getg_inner().m != h.mp {
        println("trap on wrong M", getg_inner().m, h.mp)
        return false
    }
    let f = findfunc(ctxt.sigpc())
    if not (stringslite::has_prefix(funcname(f), "runtime.debugCall") or stringslite::has_prefix(funcname(f), "debugCall")) {
        println("trap in unknown function", funcname(f))
        return false
    }
    if not sigctxt_at_trap_instruction(ctxt) {
        println("trap at non-INT3 instruction pc =", ctxt.sigpc() as Hex)
        return false
    }
    {
        let status = sigctxt_status(ctxt)
        when status is {
            0 => {
                h.debug_call_run(ctxt)
            }
            1 => {
                h.debug_call_return(ctxt)
            }
            2 => {
                h.debug_call_panic_out(ctxt)
            }
            8 => {
                h.debug_call_unsafe(ctxt)
            }
            16 => {
                h.restore_sig_context(ctxt)
                notewakeup(&h.done)
            }
            _ => {
                h.err = "unexpected debugCallV2 status" as PlainError
                notewakeup(&h.done)
            }
        }
    }
    return true
}

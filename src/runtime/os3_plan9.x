// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/os3_plan9.x
module runtime

import internal.abi
import internal.goarch
import internal.stringslite
import unsafe

// May run during STW, so write barriers are not allowed.
//x:nowritebarrierrec
function sighandler(ureg: &Ureg, note: &byte, mutable gp: &G_inner) -> integer {
    let gsignal = getg_inner()
    let mutable mp = gsignal.m
    let mutable t = SigTabT {}
    let mutable docrash: boolean = false
    let mutable sig: integer = 0
    let mutable flags: integer = 0
    let mutable level: int32 = 0
    let mutable c = &Sigctxt { u: ureg }
    let notestr = gostringnocopy(note)
    if ureg == nil or note == nil {
        print("sighandler: ureg ", ureg, " note ", note, "\n")
        jump 'throw
    }
    if notestr.length() > ERRMAX - 1 {
        print("sighandler: note is longer than ERRMAX\n")
        jump 'throw
    }
    if is_abort_pc(c.pc()) {
        jump 'throw
    }
    flags = SIG_NOTIFY
    for (_range_k, _range_v) in sigtable {
        sig = _range_k
        t = _range_v
        if stringslite::has_prefix(notestr, t.name) {
            flags = t.flags
            break
        }
    }
    if flags & SIG_PANIC != 0 and gp.throwsplit {
        flags = (flags & ~SIG_PANIC) | SIG_THROW
    }
    if flags & SIG_GO_EXIT != 0 {
        exits(add(note as unsafe::Pointer, 9) as &byte)
    }
    if flags & SIG_PANIC != 0 {
        memmove_inner(mp.m_os.notesig as unsafe::Pointer, note as unsafe::Pointer, (notestr.length() + 1) as uintptr)
        gp.sig = sig as uint32
        gp.sigpc = c.pc()
        let mutable pc = c.pc()
        let mutable sp = c.sp()
        if pc != 0 and not findfunc(pc).valid() and findfunc(*(sp as unsafe::Pointer as &uintptr)).valid() {
            pc = 0
        }
        if USES_LR {
            c.savelr(c.lr())
        }
        if pc != 0 {
            if USES_LR {
                c.setlr(pc)
            } else {
                sp -= goarch::PTR_SIZE
                *(sp as unsafe::Pointer as &uintptr) = pc
                c.setsp(sp)
            }
        }
        if USES_LR {
            c.setpc(abi::func_pcabi0(sigpanictramp))
        } else {
            c.setpc(abi::func_pcabi0(sigpanic0))
        }
        return NCONT
    }
    if flags & SIG_NOTIFY != 0 {
        if ignored_note(note) {
            return NCONT
        }
        if send_note(note) {
            return NCONT
        }
    }
    if flags & SIG_KILL != 0 {
        jump 'exit
    }
    if flags & SIG_THROW == 0 {
        return NCONT
    }
    label 'throw:
    mp.throwing = THROW_TYPE_RUNTIME
    mp.caughtsig.set(gp)
    startpanic_m()
    print(notestr, "\n")
    print("PC=", c.pc() as hex, "\n")
    print("\n")
    (level, _, docrash) = gotraceback()
    if level > 0 {
        goroutineheader(gp)
        tracebacktrap(c.pc(), c.sp(), c.lr(), gp)
        tracebackothers(gp)
        print("\n")
        dumpregs(ureg)
    }
    if docrash {
        crash()
    }
    label 'exit:
    goexitsall(note)
    exits(note)
    return NDFLT
}

function sigenable(sig: uint32) {
}

function sigdisable(sig: uint32) {
}

function sigignore(sig: uint32) {
}

//x:linkname set_process_cpu_profiler runtime.setProcessCPUProfiler
function set_process_cpu_profiler(hz: int32) {
}

//x:linkname set_thread_cpu_profiler runtime.setThreadCPUProfiler
function set_thread_cpu_profiler(hz: int32) {
    getg_inner().m.profilehz = hz
}

// GsignalStack is unused on Plan 9.
struct GsignalStack {}

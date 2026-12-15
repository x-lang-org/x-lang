// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Support for sanitizers. See runtime/cx/sigaction.go.
// Also used on linux/386 to clear the SA_RESTORER flag
// when using cx; see issue #75253.
//x:build (linux && (386 || amd64 || arm64 || loong64 || ppc64 || ppc64le)) || (freebsd && amd64)

// X 0.0.3 — src/runtime/cx_sigaction.x
module runtime

import unsafe

// cx_sigaction is filled in by runtime/cx when it is linked into the
// program, so it is only non-nil when using cx.
//x:linkname cx_sigaction _cx_sigaction
let mutable cx_sigaction: unsafe::Pointer

//x:nosplit
//x:nowritebarrierrec
function sigaction(mutable sig: uint32, new: &Sigactiont, old: &Sigactiont) {
    if MSANENABLED and new != nil {
        msanwrite(new as unsafe::Pointer, unsafe::sizeof(*new))
    }
    if ASANENABLED and new != nil {
        asanwrite(new as unsafe::Pointer, unsafe::sizeof(*new))
    }
    if cx_sigaction == nil or in_forked_child {
        sys_sigaction(sig, new, old)
    } else {
        let mutable ret: int32 = 0
        fix_sigaction_for_cx(new)
        let mutable g: &G_inner = nil
        if main_started {
            g = getg_inner()
        }
        let sp = (&sig) as unsafe::Pointer as uintptr
        when {
            g == nil => {
                ret = call_cx_sigaction(sig as uintptr, new, old)
            }
            sp < g.stack.lo or sp >= g.stack.hi => {
                ret = call_cx_sigaction(sig as uintptr, new, old)
            }
            _ => {
                systemstack(function() {
                    ret = call_cx_sigaction(sig as uintptr, new, old)
                })
            }
        }
        const EINVAL = 22
        if ret == EINVAL {
            sys_sigaction(sig, new, old)
        }
    }
    if MSANENABLED and old != nil {
        msanread(old as unsafe::Pointer, unsafe::sizeof(*old))
    }
    if ASANENABLED and old != nil {
        asanread(old as unsafe::Pointer, unsafe::sizeof(*old))
    }
}

//x:linkname call_cx_sigaction runtime.callCxSigaction
// call_cx_sigaction calls the sigaction function in the runtime/cx package
// using the GCC calling convention. It is implemented in assembly.
//x:noescape
extern function call_cx_sigaction(sig: uintptr, new: &Sigactiont, old: &Sigactiont) -> int32

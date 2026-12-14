// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Support for sanitizers. See runtime/cgo/sigaction.go.
// Also used on linux/386 to clear the SA_RESTORER flag
// when using cgo; see issue #75253.
//go:build (linux && (386 || amd64 || arm64 || loong64 || ppc64 || ppc64le)) || (freebsd && amd64)

// Translated from go1.27.5 src/runtime/cgo_sigaction.go
module runtime

import unsafe

// cgo_sigaction is filled in by runtime/cgo when it is linked into the
// program, so it is only non-nil when using cgo.
//go:linkname cgo_sigaction _cgo_sigaction
let mutable cgo_sigaction: unsafe::Pointer

//go:nosplit
//go:nowritebarrierrec
function sigaction(mutable sig: uint32, new: &Sigactiont, old: &Sigactiont) {
    if MSANENABLED and new != nil {
        msanwrite(new as unsafe::Pointer, unsafe::sizeof(*new))
    }
    if ASANENABLED and new != nil {
        asanwrite(new as unsafe::Pointer, unsafe::sizeof(*new))
    }
    if cgo_sigaction == nil or in_forked_child {
        sys_sigaction(sig, new, old)
    } else {
        let mutable ret: int32 = 0
        fix_sigaction_for_cgo(new)
        let mutable g: &G = nil
        if main_started {
            g = getg()
        }
        let sp = (&sig) as unsafe::Pointer as uintptr
        when {
            g == nil => {
                ret = call_cgo_sigaction(sig as uintptr, new, old)
            }
            sp < g.stack.lo or sp >= g.stack.hi => {
                ret = call_cgo_sigaction(sig as uintptr, new, old)
            }
            _ => {
                systemstack(function() {
                    ret = call_cgo_sigaction(sig as uintptr, new, old)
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

//go:linkname call_cgo_sigaction runtime.callCgoSigaction
// call_cgo_sigaction calls the sigaction function in the runtime/cgo package
// using the GCC calling convention. It is implemented in assembly.
//go:noescape
extern function call_cgo_sigaction(sig: uintptr, new: &Sigactiont, old: &Sigactiont) -> int32

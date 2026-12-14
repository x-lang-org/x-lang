// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build freebsd && !amd64

// Translated from go1.27.5 src/runtime/os_freebsd2.go
module runtime

import internal.abi

//go:nosplit
//go:nowritebarrierrec
function setsig(i: uint32, mutable fn: uintptr) {
    let mutable sa = Sigactiont {}
    sa.sa_flags = SA_SIGINFO | SA_ONSTACK | SA_RESTART
    sa.sa_mask = sigset_all
    if fn == abi::func_pcabi_internal(sighandler) {
        fn = abi::func_pcabi0(sigtramp)
    }
    sa.sa_handler = fn
    sigaction(i, &sa, nil)
}

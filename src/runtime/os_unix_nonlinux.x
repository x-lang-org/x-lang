// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix && !linux

// X 0.0.3 — src/runtime/os_unix_nonlinux.x
module runtime

// Sigctxt.sig_from_user reports whether the signal was sent because of a call
// to kill.
//x:nosplit
function (mutable c: &Sigctxt).sig_from_user() -> boolean {
    return c.sigcode() == SI_USER
}

// Sigctxt.sig_from_seccomp reports whether the signal was sent from seccomp.
//x:nosplit
function (c: &Sigctxt).sig_from_seccomp() -> boolean {
    return false
}

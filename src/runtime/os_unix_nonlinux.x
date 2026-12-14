// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix && !linux

// Translated from go1.27.5 src/runtime/os_unix_nonlinux.go
module runtime

// Sigctxt.sig_from_user reports whether the signal was sent because of a call
// to kill.
//go:nosplit
function (mutable c: &Sigctxt).sig_from_user() -> boolean {
    return c.sigcode() == SI_USER
}

// Sigctxt.sig_from_seccomp reports whether the signal was sent from seccomp.
//go:nosplit
function (c: &Sigctxt).sig_from_seccomp() -> boolean {
    return false
}

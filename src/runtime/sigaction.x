// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (linux && !386 && !amd64 && !arm64 && !loong64 && !ppc64 && !ppc64le) || (freebsd && !amd64)

// X 0.0.1 — src/runtime/sigaction.x
module runtime

//x:nosplit
//x:nowritebarrierrec
function sigaction(sig: uint32, new: &Sigactiont, old: &Sigactiont) {
    sys_sigaction(sig, new, old)
}

// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build dragonfly || freebsd || linux || netbsd || openbsd || solaris

// Translated from go1.27.5 src/runtime/nbpipe_pipe2.go
module runtime

import unsafe as _

//go:linkname nonblocking_pipe runtime.nonblockingPipe
function nonblocking_pipe() -> (int32, int32, int32) {
    return pipe2(O_NONBLOCK | O_CLOEXEC)
}

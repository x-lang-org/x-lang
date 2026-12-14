// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build dragonfly || freebsd || linux || netbsd || openbsd || solaris

// X 0.0.1 — src/runtime/export_pipe2_test.x
module runtime

import unsafe as _

//x:linkname pipe runtime.Pipe
export function pipe() -> (int32, int32, int32) {
    return pipe2(0)
}

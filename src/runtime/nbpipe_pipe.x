// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix || darwin

// X 0.0.1 — src/runtime/nbpipe_pipe.x
module runtime

import unsafe as _

//x:linkname nonblocking_pipe runtime.nonblockingPipe
function nonblocking_pipe() -> (int32, int32, int32) {
    let mutable r: int32 = 0
    let mutable w: int32 = 0
    let mutable errno: int32 = 0
    (r, w, errno) = pipe()
    if errno != 0 {
        return (-1, -1, errno)
    }
    closeonexec(r)
    set_nonblock(r)
    closeonexec(w)
    set_nonblock(w)
    return (r, w, errno)
}

// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !faketime

// X 0.0.3 — src/syscall/time_nofake.x
module syscall

import unsafe as _

const FAKETIME = false

//x:linkname faketime_write syscall.faketimeWrite
function faketime_write(fd: integer, p: [byte]) -> integer {
    panic("not implemented")
}

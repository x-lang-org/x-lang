// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && go1.24

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/vgetrandom_linux.x
module unix

import unsafe as _

//x:linkname vgetrandom runtime.vgetrandom
//x:noescape
extern function vgetrandom(p: [byte], flags: uint32) -> (integer, boolean)

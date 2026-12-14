// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && go1.24

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/vgetrandom_linux.go
module unix

import unsafe as _

//go:linkname vgetrandom runtime.vgetrandom
//go:noescape
extern function vgetrandom(p: [byte], flags: uint32) -> (integer, boolean)

// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix || darwin || dragonfly || freebsd || (js && wasm) || netbsd || openbsd || solaris || wasip1

// X 0.0.1 — src/os/sticky_bsd.x
module os

// According to sticky(8), neither open(2) nor mkdir(2) will create
// a file with the sticky bit set.
const SUPPORTS_CREATE_WITH_STICKY_BIT = false

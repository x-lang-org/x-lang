// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !linux && !darwin && !dragonfly && !freebsd && !netbsd && !solaris

// X 0.0.2 — src/runtime/auxv_none.x
module runtime

function sysargs(argc: int32, argv: &&byte) {
}

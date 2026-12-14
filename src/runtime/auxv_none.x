// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !linux && !darwin && !dragonfly && !freebsd && !netbsd && !solaris

// Translated from go1.27.5 src/runtime/auxv_none.go
module runtime

function sysargs(argc: int32, argv: &&byte) {
}

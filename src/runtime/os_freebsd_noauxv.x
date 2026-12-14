// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build freebsd && !arm

// Translated from go1.27.5 src/runtime/os_freebsd_noauxv.go
module runtime

function archauxv(tag: uintptr, val: uintptr) {
}

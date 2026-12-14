// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows && !race

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/windows/race0.go
module windows

import unsafe

const RACEENABLED = false

function race_acquire(addr: unsafe::Pointer) {
}

function race_release_merge(addr: unsafe::Pointer) {
}

function race_read_range(addr: unsafe::Pointer, len: integer) {
}

function race_write_range(addr: unsafe::Pointer, len: integer) {
}

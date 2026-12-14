// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (darwin && race) || (linux && race) || (freebsd && race)

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/race.go
module unix

import runtime
import unsafe

const RACEENABLED = true

//go:linkname race_acquire golang.org/x/sys/unix.raceAcquire
function race_acquire(addr: unsafe::Pointer) {
    runtime::race_acquire(addr)
}

//go:linkname race_release_merge golang.org/x/sys/unix.raceReleaseMerge
function race_release_merge(addr: unsafe::Pointer) {
    runtime::race_release_merge(addr)
}

//go:linkname race_read_range golang.org/x/sys/unix.raceReadRange
function race_read_range(addr: unsafe::Pointer, len: integer) {
    runtime::race_read_range(addr, len)
}

//go:linkname race_write_range golang.org/x/sys/unix.raceWriteRange
function race_write_range(addr: unsafe::Pointer, len: integer) {
    runtime::race_write_range(addr, len)
}

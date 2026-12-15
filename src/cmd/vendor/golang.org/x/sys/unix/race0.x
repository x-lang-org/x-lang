// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix || (darwin && !race) || (linux && !race) || (freebsd && !race) || netbsd || openbsd || solaris || dragonfly || zos

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/race0.x
module unix

import unsafe

const RACEENABLED = false

//x:linkname race_acquire cmd/vendor/golang.org/x/sys/unix.raceAcquire
function race_acquire(addr: unsafe::Pointer) {
}

//x:linkname race_release_merge cmd/vendor/golang.org/x/sys/unix.raceReleaseMerge
function race_release_merge(addr: unsafe::Pointer) {
}

//x:linkname race_read_range cmd/vendor/golang.org/x/sys/unix.raceReadRange
function race_read_range(addr: unsafe::Pointer, len: integer) {
}

//x:linkname race_write_range cmd/vendor/golang.org/x/sys/unix.raceWriteRange
function race_write_range(addr: unsafe::Pointer, len: integer) {
}

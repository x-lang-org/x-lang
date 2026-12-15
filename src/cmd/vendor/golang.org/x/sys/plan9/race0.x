// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build plan9 && !race

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/plan9/race0.x
module plan9

import unsafe

const RACEENABLED = false

//x:linkname race_acquire cmd/vendor/golang.org/x/sys/plan9.raceAcquire
function race_acquire(addr: unsafe::Pointer) {
}

//x:linkname race_release_merge cmd/vendor/golang.org/x/sys/plan9.raceReleaseMerge
function race_release_merge(addr: unsafe::Pointer) {
}

//x:linkname race_read_range cmd/vendor/golang.org/x/sys/plan9.raceReadRange
function race_read_range(addr: unsafe::Pointer, len: integer) {
}

//x:linkname race_write_range cmd/vendor/golang.org/x/sys/plan9.raceWriteRange
function race_write_range(addr: unsafe::Pointer, len: integer) {
}

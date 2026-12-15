// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build plan9 && race

// X 0.0.2 — src/cmd/vendor/golang.org/x/sys/plan9/race.x
module plan9

import runtime
import unsafe

const RACEENABLED = true

//x:linkname race_acquire cmd/vendor/golang.org/x/sys/plan9.raceAcquire
function race_acquire(addr: unsafe::Pointer) {
    runtime::race_acquire(addr)
}

//x:linkname race_release_merge cmd/vendor/golang.org/x/sys/plan9.raceReleaseMerge
function race_release_merge(addr: unsafe::Pointer) {
    runtime::race_release_merge(addr)
}

//x:linkname race_read_range cmd/vendor/golang.org/x/sys/plan9.raceReadRange
function race_read_range(addr: unsafe::Pointer, len: integer) {
    runtime::race_read_range(addr, len)
}

//x:linkname race_write_range cmd/vendor/golang.org/x/sys/plan9.raceWriteRange
function race_write_range(addr: unsafe::Pointer, len: integer) {
    runtime::race_write_range(addr, len)
}

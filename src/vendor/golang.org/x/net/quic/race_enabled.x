// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build race

// X 0.0.2 — src/vendor/golang.org/x/net/quic/race_enabled.x
module quic

import runtime
import unsafe

// Our synchronization here is rather coarse-grained since we always use the
// address of quicSync. As such, it will not differentiate between, for
// example, reads and writes to different QUIC streams.
// However, this is consistent with our synchronization for net/http, and
// mostly only matters for testing.
let mutable quic_sync: uint64

function race_acquire() {
    runtime::race_acquire((&quic_sync) as unsafe::Pointer)
}

function race_release_merge() {
    runtime::race_release_merge((&quic_sync) as unsafe::Pointer)
}

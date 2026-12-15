// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/internal/coverage/calloc/batchcounteralloc.x
module calloc

export struct BatchCounterAlloc {
    pool: [uint32],
}

export function (mutable ca: &BatchCounterAlloc).allocate_counters(n: integer) -> [uint32] {
    const CHUNK = 8192
    if n > ca.pool.capacity() {
        let mutable siz = CHUNK
        if n > CHUNK {
            siz = n
        }
        ca.pool = ([uint32])::with_length(siz)
    }
    let rv = ca.pool[..<n]
    ca.pool = ca.pool[n..]
    return rv
}

// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/wasmmemsize.dir/main.x
module main

import fmt
import io
import unsafe as _

// Wasm page size.
const PAGE_SIZE = 64 * 1024

// Expect less than 3 MB + 1 page of memory usage for a small wasm
// program. This reflects the current allocator. If the allocator
// changes, update this value.
const WANT = (3 << 20) + PAGE_SIZE

let w = io::discard

function main() {
    fmt::fprintln(w, "hello world")
    let sz = (current_memory() as uintptr) * PAGE_SIZE
    if sz > WANT {
        fmt::printf("FAIL: unexpected memory size %d, want <= %d\n", sz, WANT)
    }
}

//x:linkname current_memory main.currentMemory
extern function current_memory() -> int32

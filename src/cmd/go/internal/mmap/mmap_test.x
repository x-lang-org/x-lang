// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/mmap/mmap_test.go
module mmap

import bytes
import testing

// test_mmap does a round trip to make sure the slice returned by
// mmap contains the same data as was written to the file. It's
// a test on one of the issues in #71059: on Windows we were
// returning a slice containing all the data in the mmapped pages,
// which could be longer than the file.
export function test_mmap(mutable t: &testing::T) {
    let f = "testdata/small_file.txt"
    let want = "This file is shorter than 4096 bytes.\n" as [byte]
    let (data, _, err) = mmap(f)
    if err != nil {
        t.common.fatalf("calling Mmap: %v", err)
    }
    if not bytes::equal(data.data, want) {
        t.common.fatalf("mmapped data slice: got %q; want %q", data.data, want)
    }
}

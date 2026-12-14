// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !unix

// X 0.0.1 — src/cmd/internal/bio/buf_nommap.x
module bio

function (r: &Reader).slice_os(length: uint64) -> ([byte], boolean) {
    return (nil, false)
}

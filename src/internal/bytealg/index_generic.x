// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !amd64 && !arm64 && !loong64 && !s390x && !ppc64le && !ppc64

// Translated from go1.27.5 src/internal/bytealg/index_generic.go
module bytealg

export const MAX_BRUTE_FORCE = 0

// index returns the index of the first instance of b in a, or -1 if b is not present in a.
// Requires 2 <= b.length() <= MaxLen.
export function index(a: [byte], b: [byte]) -> integer {
    panic("unimplemented")
}

// index_string returns the index of the first instance of b in a, or -1 if b is not present in a.
// Requires 2 <= b.length() <= MaxLen.
export function index_string(a: string, b: string) -> integer {
    panic("unimplemented")
}

// cutover reports the number of failures of IndexByte we should tolerate
// before switching over to Index.
// n is the number of bytes processed so far.
// See the bytes.Index implementation for details.
export function cutover(n: integer) -> integer {
    panic("unimplemented")
}

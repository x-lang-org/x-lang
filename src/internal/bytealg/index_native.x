// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build amd64 || arm64 || loong64 || s390x || ppc64le || ppc64

// Translated from go1.27.5 src/internal/bytealg/index_native.go
module bytealg

import unsafe as _

//go:linkname index internal/bytealg.Index
// index returns the index of the first instance of b in a, or -1 if b is not present in a.
// Requires 2 <= b.length() <= MaxLen.
//go:noescape
export extern function index(a: [byte], b: [byte]) -> integer

//go:linkname index_string internal/bytealg.IndexString
// index_string returns the index of the first instance of b in a, or -1 if b is not present in a.
// Requires 2 <= b.length() <= MaxLen.
//go:noescape
export extern function index_string(a: string, b: string) -> integer

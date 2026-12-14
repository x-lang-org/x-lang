// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !compiler_bootstrap

// Translated from go1.27.5 src/strconv/bytealg.go
module strconv

import internal.bytealg

// index returns the index of the first instance of c in s, or -1 if missing.
function index(s: string, c: byte) -> integer {
    return bytealg::index_byte_string(s, c)
}

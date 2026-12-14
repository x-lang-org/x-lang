// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue24161arg/def.go
module issue24161arg

import "C" as c

function test24161array() -> c::CFArrayRef {
    return c::cf_array_create(0, nil, 0, nil)
}

// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build go1.21

// Translated from go1.27.5 src/vendor/golang.org/x/sys/cpu/runtime_auxv_go121.go
module cpu

import unsafe as _

//go:linkname runtime_get_auxv runtime.getAuxv
extern function runtime_get_auxv() -> [uintptr]

function init() {
    get_auxv_fn = runtime_get_auxv
}

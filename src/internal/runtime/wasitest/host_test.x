// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/wasitest/host_test.go
module wasi_test

import flag

let mutable target: string = ""

function init() {
    flag::string_var(&target, "target", "", "")
}

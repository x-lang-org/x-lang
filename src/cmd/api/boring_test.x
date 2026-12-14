// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build boringcrypto

// Translated from go1.27.5 src/cmd/api/boring_test.go
module main

import fmt
import os

function init() {
    fmt::printf("SKIP with boringcrypto enabled\n")
    os::exit(0)
}

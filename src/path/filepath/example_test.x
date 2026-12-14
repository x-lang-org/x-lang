// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/path/filepath/example_test.go
module filepath_test

import fmt
import path.filepath

export function example_ext() {
    fmt::printf("No dots: %q\n", filepath::ext("index"))
    fmt::printf("One dot: %q\n", filepath::ext("index.js"))
    fmt::printf("Two dots: %q\n", filepath::ext("main.test.js"))
}

// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module lib

import "C" as c
import fmt

export function doc() {
    C::function_()
    fmt::println("called c function")
}

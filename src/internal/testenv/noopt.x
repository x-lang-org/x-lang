// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build noopt

// X 0.0.2 — src/internal/testenv/noopt.x
module testenv

// optimization_off reports whether optimization is disabled.
export function optimization_off() -> boolean {
    return true
}

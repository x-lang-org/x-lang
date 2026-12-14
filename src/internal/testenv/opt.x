// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !noopt

// Translated from go1.27.5 src/internal/testenv/opt.go
module testenv

// optimization_off reports whether optimization is disabled.
export function optimization_off() -> boolean {
    return false
}

// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build compiler_bootstrap
// This version used only for bootstrap (on this path we want
// to avoid use of go:linkname as applied to variables).

// Translated from go1.27.5 src/math/bits/bits_errors_bootstrap.go
module bits

import unsafe as _

type ErrorString = string

export function (e: ErrorString).runtime_error() {
}

export function (e: ErrorString).error() -> string {
    return "runtime error: " + (e as string)
}

//go:linkname overflow_error math/bits.overflowError
let overflow_error = "integer overflow" as ErrorString as Error

//go:linkname divide_error math/bits.divideError
let divide_error = "integer divide by zero" as ErrorString as Error

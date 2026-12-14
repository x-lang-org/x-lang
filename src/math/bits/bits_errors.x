// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !compiler_bootstrap

// Translated from go1.27.5 src/math/bits/bits_errors.go
module bits

import unsafe as _

//go:linkname overflowError runtime.overflowError
let mutable overflow_error: Error = nil

//go:linkname divideError runtime.divideError
let mutable divide_error: Error = nil

// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !compiler_bootstrap

// X 0.0.1 — src/math/bits/bits_errors.x
module bits

import unsafe as _

//x:linkname overflow_error runtime.overflowError
let mutable overflow_error: Error

//x:linkname divide_error runtime.divideError
let mutable divide_error: Error

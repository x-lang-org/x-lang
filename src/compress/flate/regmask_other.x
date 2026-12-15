// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !amd64

// X 0.0.3 — src/compress/flate/regmask_other.x
module flate

// shiftMask is a no-op shift mask for non-x86-64.
// The compiler will optimize it away.
const REG8_SIZE_MASK64 = 0xff

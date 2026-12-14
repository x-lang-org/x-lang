// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build amd64 || s390x

// Translated from go1.27.5 src/math/log_asm.go
module math

import unsafe as _

const HAVE_ARCH_LOG = true

//go:linkname arch_log math.archLog
extern function arch_log(x: float) -> float

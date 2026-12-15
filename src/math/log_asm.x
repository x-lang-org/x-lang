// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build amd64 || s390x

// X 0.0.3 — src/math/log_asm.x
module math

import unsafe as _

const HAVE_ARCH_LOG = true

//x:linkname arch_log math.archLog
extern function arch_log(x: float) -> float

// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !amd64 && !s390x

// X 0.0.1 — src/math/log_stub.x
module math

import unsafe as _

const HAVE_ARCH_LOG = false

//x:linkname arch_log math.archLog
function arch_log(x: float) -> float {
    panic("not implemented")
}

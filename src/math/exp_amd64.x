// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build amd64

// X 0.0.1 — src/math/exp_amd64.x
module math

import internal.cpu
import unsafe as _

//x:linkname use_fma math.useFMA
let use_fma = cpu::x86.has_avx and cpu::x86.has_fma

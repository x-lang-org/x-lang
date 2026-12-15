// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build gccgo

// X 0.0.2 — src/cmd/dist/util_gccgo.x
module main

import unsafe as _

//x:linkname use_vf_pv1 cmd/dist.useVFPv1
function use_vf_pv1() {
}

//x:linkname use_vf_pv3 cmd/dist.useVFPv3
function use_vf_pv3() {
}

//x:linkname use_ar_mv6_k cmd/dist.useARMv6K
function use_ar_mv6_k() {
}

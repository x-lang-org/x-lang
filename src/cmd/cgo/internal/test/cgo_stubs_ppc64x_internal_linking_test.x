// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (ppc64 || ppc64le) && internal

// X 0.0.1 — src/cmd/cgo/internal/test/cgo_stubs_ppc64x_internal_linking_test.x
module cgotest

import testing

// If gcc is used, and linking internally, __mulsc3 and __muldc3
// will be linked in from libgcc which make several R_PPC64_TOC16_DS
// relocations which may not be resolvable with the internal linker.
function test8694_inner(mutable t: &testing::T) {
    t.skip("not supported on ppc64/ppc64le with internal linking")
}

function test9510_inner(mutable t: &testing::T) {
    t.skip("not supported on ppc64/ppc64le with internal linking")
}

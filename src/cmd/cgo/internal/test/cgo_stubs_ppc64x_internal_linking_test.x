// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (ppc64 || ppc64le) && internal

// Translated from go1.27.5 src/cmd/cgo/internal/test/cgo_stubs_ppc64x_internal_linking_test.go
module cgotest

import testing

// If gcc is used, and linking internally, __mulsc3 and __muldc3
// will be linked in from libgcc which make several R_PPC64_TOC16_DS
// relocations which may not be resolvable with the internal linker.
function test8694(mutable t: &testing::T) {
    t.common.skip("not supported on ppc64/ppc64le with internal linking")
}

function test9510(mutable t: &testing::T) {
    t.common.skip("not supported on ppc64/ppc64le with internal linking")
}

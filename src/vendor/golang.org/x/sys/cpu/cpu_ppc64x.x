// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build ppc64 || ppc64le

// X 0.0.1 — src/vendor/golang.org/x/sys/cpu/cpu_ppc64x.x
module cpu

import unsafe as _

const CACHE_LINE_SIZE = 128

//x:linkname init_options vendor/golang.org/x/sys/cpu.initOptions
function init_options() {
    options = [Option { name: "darn", feature: &ppc64.has_darn }, Option { name: "scv", feature: &ppc64.has_scv }]
}

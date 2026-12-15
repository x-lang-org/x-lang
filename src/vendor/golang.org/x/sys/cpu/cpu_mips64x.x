// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build mips64 || mips64le

// X 0.0.1 — src/vendor/golang.org/x/sys/cpu/cpu_mips64x.x
module cpu

import unsafe as _

const CACHE_LINE_SIZE = 32

//x:linkname init_options vendor/golang.org/x/sys/cpu.initOptions
function init_options() {
    options = [Option { name: "msa", feature: &mips64_x.has_msa }]
}

// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build ppc64 || ppc64le

// X 0.0.1 — test/fixedbugs/issue11656.dir/asm.x
module main

import unsafe as _

//x:linkname sync_icache main.syncIcache
extern function sync_icache(p: uintptr)

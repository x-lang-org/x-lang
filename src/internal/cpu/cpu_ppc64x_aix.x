// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build ppc64 || ppc64le

// X 0.0.1 — src/internal/cpu/cpu_ppc64x_aix.x
module cpu

// getsystemcfg constants
const SC_IMPL = 2

const IMPL_POWER8 = 0x10000

const IMPL_POWER9 = 0x20000

const IMPL_POWER10 = 0x40000

function osinit() {
    let impl = getsystemcfg(SC_IMPL)
    ppc64.is_power8 = is_set(impl, IMPL_POWER8)
    ppc64.is_power9 = is_set(impl, IMPL_POWER9)
    ppc64.is_power10 = is_set(impl, IMPL_POWER10)
}

// getsystemcfg is defined in runtime/os2_aix.go
extern function getsystemcfg(label: uint) -> uint

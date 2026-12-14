// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build gc

// Translated from go1.27.5 src/cmd/dist/util_gc.go
module main

import unsafe as _

//go:linkname use_vf_pv1 cmd/dist.useVFPv1
// use_vf_pv1 tries to execute one VFPv1 instruction on ARM.
// It will crash the current process if VFPv1 is missing.
extern function use_vf_pv1()

//go:linkname use_vf_pv3 cmd/dist.useVFPv3
// use_vf_pv3 tries to execute one VFPv3 instruction on ARM.
// It will crash the current process if VFPv3 is missing.
extern function use_vf_pv3()

//go:linkname use_ar_mv6_k cmd/dist.useARMv6K
// use_ar_mv6_k tries to run ARMv6K instructions on ARM.
// It will crash the current process if it doesn't implement
// ARMv6K or above.
extern function use_ar_mv6_k()

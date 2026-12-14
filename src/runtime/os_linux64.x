// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && !(386 || arm || mips || mipsle || (gccgo && (ppc || s390)))

// Translated from go1.27.5 src/runtime/os_linux64.go
module runtime

import unsafe

//go:linkname configure64bits_time_on32_bits_architectures runtime.configure64bitsTimeOn32BitsArchitectures
function configure64bits_time_on32_bits_architectures() {
}

//go:noescape
extern function futex(addr: unsafe::Pointer, op: int32, val: uint32, ts: &Timespec, addr2: unsafe::Pointer, val3: uint32) -> int32

//go:noescape
extern function timer_settime(timerid: int32, flags: int32, new: &Itimerspec, old: &Itimerspec) -> int32

// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && !(386 || arm || mips || mipsle || (gccgo && (ppc || s390)))

// X 0.0.3 — src/runtime/os_linux64.x
module runtime

import unsafe

//x:linkname configure64bits_time_on32_bits_architectures runtime.configure64bitsTimeOn32BitsArchitectures
function configure64bits_time_on32_bits_architectures() {
}

//x:noescape
extern function futex(addr: unsafe::Pointer, op: int32, val: uint32, ts: &Timespec, addr2: unsafe::Pointer, val3: uint32) -> int32

//x:noescape
extern function timer_settime(timerid: int32, flags: int32, new: &Itimerspec, old: &Itimerspec) -> int32

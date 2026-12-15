// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux

// X 0.0.2 — src/runtime/stubs_linux.x
module runtime

import unsafe

extern function sbrk0() -> uintptr

// Called from write_err_android.go only, but defined in sys_linux_*.s;
// declared here (instead of in write_err_android.go) for go vet on non-android builds.
// The return value is the raw syscall result, which may encode an error number.
//x:noescape
extern function access(name: &byte, mode: int32) -> int32

extern function connect(fd: int32, addr: unsafe::Pointer, len: int32) -> int32

extern function socket(domain: int32, typ: int32, prot: int32) -> int32

// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && !386 && !arm

// X 0.0.1 — src/syscall/setuidgid_linux.x
module syscall

const SYS_GETEUID_inner = SYS_GETEUID

const SYS_SETGID_inner = SYS_SETGID

const SYS_SETUID_inner = SYS_SETUID

const SYS_SETREGID_inner = SYS_SETREGID

const SYS_SETREUID_inner = SYS_SETREUID

const SYS_SETRESGID_inner = SYS_SETRESGID

const SYS_SETRESUID_inner = SYS_SETRESUID

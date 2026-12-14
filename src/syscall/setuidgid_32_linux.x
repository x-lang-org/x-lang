// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && (386 || arm)

// Translated from go1.27.5 src/syscall/setuidgid_32_linux.go
module syscall

const SYS_GETEUID_inner = SYS_GETEUID32

const SYS_SETGID_inner = SYS_SETGID32

const SYS_SETUID_inner = SYS_SETUID32

const SYS_SETREGID_inner = SYS_SETREGID32

const SYS_SETREUID_inner = SYS_SETREUID32

const SYS_SETRESGID_inner = SYS_SETRESGID32

const SYS_SETRESUID_inner = SYS_SETRESUID32

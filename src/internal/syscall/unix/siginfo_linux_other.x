// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && !(mips || mipsle || mips64 || mips64le)

// Translated from go1.27.5 src/internal/syscall/unix/siginfo_linux_other.go
module unix

struct SiErrnoCode {
    export errno: int32,
    export code: int32,
}

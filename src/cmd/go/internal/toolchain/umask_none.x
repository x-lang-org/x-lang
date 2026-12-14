// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !(darwin || freebsd || linux || netbsd || openbsd)

// Translated from go1.27.5 src/cmd/go/internal/toolchain/umask_none.go
module toolchain

import io.fs

function sys_write_bits() -> fs::FileMode {
    return 0o700
}

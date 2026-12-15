// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !(darwin || freebsd || linux || netbsd || openbsd)

// X 0.0.3 — src/cmd/go/internal/toolchain/umask_none.x
module toolchain

import io.fs

function sys_write_bits() -> fs::FileMode {
    return 0o700
}

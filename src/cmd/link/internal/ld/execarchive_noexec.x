// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build wasm || windows

// X 0.0.2 — src/cmd/link/internal/ld/execarchive_noexec.x
module ld

const SYSCALL_EXEC_SUPPORTED = false

function (ctxt: &Link).exec_archive(argv: [string]) {
    panic("should never arrive here")
}

// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build js || wasip1

// X 0.0.1 — src/cmd/go/internal/toolchain/exec_stub.x
module toolchain

import cmd.go.internal.base

function exec_go_toolchain(gotoolchain: string, dir: string, exe: string) {
    base::fatalf("execGoToolchain unsupported")
}

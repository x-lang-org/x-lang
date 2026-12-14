// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js || wasip1

// Translated from go1.27.5 src/cmd/go/internal/toolchain/exec_stub.go
module toolchain

import cmd.go.internal.base

function exec_go_toolchain(gotoolchain: string, dir: string, exe: string) {
    base::fatalf("execGoToolchain unsupported")
}

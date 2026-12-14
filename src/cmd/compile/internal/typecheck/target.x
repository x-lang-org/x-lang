// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:generate go run mkbuiltin.go

// X 0.0.1 — src/cmd/compile/internal/typecheck/target.x
module typecheck

import cmd.compile.internal.ir

// target is the package being compiled.
export let mutable target: &ir::Package

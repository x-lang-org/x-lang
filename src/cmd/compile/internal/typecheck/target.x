// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:generate go run mkbuiltin.go

// Translated from go1.27.5 src/cmd/compile/internal/typecheck/target.go
module typecheck

import cmd.compile.internal.ir

// target is the package being compiled.
export let mutable target: &ir::Package = nil

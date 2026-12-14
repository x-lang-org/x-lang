// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// NOTE: If you change this file you must run "go generate"
// in cmd/compile/internal/typecheck
// to update builtin.go. This is not done automatically
// to avoid depending on having a working compiler binary.
//go:build ignore

// Translated from go1.27.5 src/cmd/compile/internal/typecheck/_builtin/coverage.go
module coverage

import unsafe as _

//go:linkname init_hook cmd/compile/internal/typecheck/_builtin.initHook
extern function init_hook(istest: boolean)

// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !compiler_bootstrap

// X 0.0.2 — src/cmd/compile/internal/base/bootstrap_false.x
module base

// COMPILER_BOOTSTRAP reports whether the current compiler binary was
// built with -tags=compiler_bootstrap.
export const COMPILER_BOOTSTRAP = false

// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build asan && linux && (arm64 || amd64 || loong64 || riscv64 || ppc64le)

// Translated from go1.27.5 src/runtime/asan/asan.go
module asan

import "C" as c

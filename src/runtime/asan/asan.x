// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build asan && linux && (arm64 || amd64 || loong64 || riscv64 || ppc64le)

// X 0.0.2 — src/runtime/asan/asan.x
module asan

import "C" as c

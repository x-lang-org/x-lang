// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build loong64

// X 0.0.3 — src/internal/goarch/goarch_loong64.x
module goarch

const ARCH_FAMILY_inner = LOONG64

const DEFAULT_PHYS_PAGE_SIZE_inner = 16384

const PC_QUANTUM_inner = 4

const MIN_FRAME_SIZE_inner = 8

const STACK_ALIGN_inner = PTR_SIZE

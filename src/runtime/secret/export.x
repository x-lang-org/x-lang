// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.runtimesecret

// X 0.0.1 — src/runtime/secret/export.x
module secret

import internal.cpu
import unsafe

const OFFSET_X86_HAS_AVX = unsafe::offsetof(cpu::x86.has_avx)

const OFFSET_X86_HAS_AVX512 = unsafe::offsetof(cpu::x86.has_avx512)

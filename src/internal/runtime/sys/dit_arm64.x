// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build arm64

// Translated from go1.27.5 src/internal/runtime/sys/dit_arm64.go
module sys

import internal.cpu
import unsafe

//go:linkname dit_supported internal/runtime/sys.DITSupported
export let dit_supported = cpu::arm64.has_dit

const OFFSET_ARM64_HAS_SB = unsafe::offsetof(cpu::arm64.has_sb)

//go:linkname enable_dit internal/runtime/sys.EnableDIT
export extern function enable_dit() -> boolean

//go:linkname dit_enabled internal/runtime/sys.DITEnabled
export extern function dit_enabled() -> boolean

//go:linkname disable_dit internal/runtime/sys.DisableDIT
export extern function disable_dit()

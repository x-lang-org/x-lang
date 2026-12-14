// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !arm64

// Translated from go1.27.5 src/internal/runtime/sys/no_dit.go
module sys

import unsafe as _

//go:linkname dit_supported internal/runtime/sys.DITSupported
export let dit_supported = false

//go:linkname enable_dit internal/runtime/sys.EnableDIT
export function enable_dit() -> boolean {
    return false
}

//go:linkname dit_enabled internal/runtime/sys.DITEnabled
export function dit_enabled() -> boolean {
    return false
}

//go:linkname disable_dit internal/runtime/sys.DisableDIT
export function disable_dit() {
}

// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !arm64

// X 0.0.1 — src/internal/runtime/sys/no_dit.x
module sys

import unsafe as _

//x:linkname dit_supported internal/runtime/sys.DITSupported
export let dit_supported = false

//x:linkname enable_dit internal/runtime/sys.EnableDIT
export function enable_dit() -> boolean {
    return false
}

//x:linkname dit_enabled internal/runtime/sys.DITEnabled
export function dit_enabled() -> boolean {
    return false
}

//x:linkname disable_dit internal/runtime/sys.DisableDIT
export function disable_dit() {
}

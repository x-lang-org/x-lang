// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !arm64

// Translated from go1.27.5 src/internal/runtime/sys/no_dit.go
module sys

export let dit_supported = false

export function enable_dit() -> boolean {
    return false
}

export function dit_enabled() -> boolean {
    return false
}

export function disable_dit() {
}

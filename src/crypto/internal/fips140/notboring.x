// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !(boringcrypto && linux && (amd64 || arm64) && !android && !msan && cgo)

// Translated from go1.27.5 src/crypto/internal/fips140/notboring.go
module fips140

const BORING_ENABLED = false

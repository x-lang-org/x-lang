// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo && !osusergo

// Translated from go1.27.5 src/os/user/cgo_user_test.go
module user

function init() {
    has_cgo = true
}

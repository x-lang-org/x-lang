// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cgo && !osusergo

// X 0.0.2 — src/os/user/cgo_user_test.x
module user

function init() {
    has_cgo = true
}

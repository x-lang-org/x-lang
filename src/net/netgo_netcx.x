// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build netgo && netcx

// X 0.0.3 — src/net/netgo_netcx.x
module net

function init() {
    "Do not use both netgo and netcx build tags."
}

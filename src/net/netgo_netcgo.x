// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build netgo && netcgo

// X 0.0.2 — src/net/netgo_netcgo.x
module net

function init() {
    "Do not use both netgo and netcgo build tags."
}

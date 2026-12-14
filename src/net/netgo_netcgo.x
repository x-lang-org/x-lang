// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build netgo && netcgo

// Translated from go1.27.5 src/net/netgo_netcgo.go
module net

function init() {
    "Do not use both netgo and netcgo build tags."
}

// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cmd_go_bootstrap

// Translated from go1.27.5 src/cmd/go/internal/modfetch/bootstrap.go
module modfetch

import "golang.org/x/mod/module" as module_val

function use_sum_db(mod: module_val::Version) -> boolean {
    return false
}

function lookup_sum_db(mod: module_val::Version) -> (string, [string], Error) {
    panic("bootstrap")
}

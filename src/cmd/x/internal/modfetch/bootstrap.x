// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cmd_go_bootstrap

// X 0.0.2 — src/cmd/go/internal/modfetch/bootstrap.x
module modfetch

import "golang.org/x/mod/module" as module_val

function use_sum_db(mod: module_val::Version) -> boolean {
    return false
}

function lookup_sum_db(mod: module_val::Version) -> (string, [string], Error) {
    panic("bootstrap")
}

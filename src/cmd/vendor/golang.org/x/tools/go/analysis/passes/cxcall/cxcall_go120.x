// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !go1.21

// X 0.0.3 — src/cmd/vendor/golang.org/x/tools/go/analysis/passes/cxcall/cxcall_go120.x
module cxcall

import x.types

function set_go_version(tc: &types::Config, pkg: &types::Package) {
}

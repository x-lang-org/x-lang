// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build go1.21

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/analysis/passes/cgocall/cgocall_go121.x
module cgocall

import go.types

function set_go_version(mutable tc: &types::Config, mutable pkg: &types::Package) {
    tc.go_version = pkg.go_version()
}

// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !go1.21

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/cgocall/cgocall_go120.go
module cgocall

import go.types

function set_go_version(tc: &types::Config, pkg: &types::Package) {
}

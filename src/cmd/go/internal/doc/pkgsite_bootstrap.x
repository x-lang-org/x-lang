// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cmd_go_bootstrap
// Don't build the pkgsite code into go_bootstrap because it depends on net.

// Translated from go1.27.5 src/cmd/go/internal/doc/pkgsite_bootstrap.go
module doc

import context

function do_pkgsite(_: context::Context, _: string, _: string) -> Error {
    return nil
}

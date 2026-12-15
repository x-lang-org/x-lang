// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cmd_go_bootstrap
// Don't build the pkgsite code into go_bootstrap because it depends on net.

// X 0.0.2 — src/cmd/go/internal/doc/pkgsite_bootstrap.x
module doc

import context

function do_pkgsite(_: context::Context, _: string, _: string) -> Error {
    return nil
}

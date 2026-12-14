// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cmd_go_bootstrap
// This code is compiled only into the bootstrap 'go' binary.
// These stubs avoid importing packages with large dependency
// trees that potentially require C linking,
// like the use of "net/http" in vcs.go.

// Translated from go1.27.5 src/cmd/go/internal/web/bootstrap.go
module web

import errors
import net.url as urlpkg

function get(security: SecurityMode, url: &urlpkg::URL) -> (&Response, Error) {
    return (nil, errors::new("no http in bootstrap go command"))
}

function open_browser(url: string) -> boolean {
    return false
}

function is_local_host(u: &urlpkg::URL) -> boolean {
    return false
}

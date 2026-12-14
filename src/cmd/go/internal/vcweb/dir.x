// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/vcweb/dir.go
module vcweb

import log
import net.http

// DirHandler is a vcsHandler that serves the raw contents of a directory.
struct DirHandler {}

export function (&DirHandler).available() -> boolean {
    return true
}

export function (&DirHandler).handler(dir: string, env: [string], logger: &log::Logger) -> (http::Handler, Error) {
    return (http::file_server(dir as http::Dir), nil)
}

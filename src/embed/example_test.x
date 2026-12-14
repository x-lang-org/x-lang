// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/embed/example_test.go
module embed_test

import embed
import log
import net.http

//go:embed internal/embedtest/testdata/*.txt
let mutable content = embed::FS {}

export function example() {
    let mutable mux = http::new_serve_mux()
    mux.handle("/", http::file_server(http::fs(content)))
    let err = http::listen_and_serve(":8080", mux)
    if err != nil {
        log::fatal(err)
    }
}

// errorcheck -d=panic
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 1979
// used to get internal compiler error too

// X 0.0.1 — test/fixedbugs/bug358.x
module main

import net.http

function make_handler(fn: (http::ResponseWriter, &http::Request, string) -> unit) -> http::HandlerFunc {
    return /* unhandled *ast.FuncType */ ()
}

export struct Page {
    export title: string,
    export body: [byte],
}

// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (!linux && !freebsd && !darwin) || !cgo

// X 0.0.2 — src/plugin/plugin_stubs.x
module plugin

import errors

function lookup(p: &Plugin, sym_name: string) -> (Symbol, Error) {
    return (nil, errors::new("plugin: not implemented"))
}

function open_inner(name: string) -> (&Plugin, Error) {
    return (nil, errors::new("plugin: not implemented"))
}

// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (!linux && !freebsd && !darwin) || !cgo

// Translated from go1.27.5 src/plugin/plugin_stubs.go
module plugin

import errors

function lookup(p: &Plugin, sym_name: string) -> (Symbol, Error) {
    return (nil, errors::new("plugin: not implemented"))
}

function open_inner(name: string) -> (&Plugin, Error) {
    return (nil, errors::new("plugin: not implemented"))
}

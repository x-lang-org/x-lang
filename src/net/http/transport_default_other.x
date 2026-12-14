// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !wasm

// Translated from go1.27.5 src/net/http/transport_default_other.go
module http

import context
import net

function default_transport_dial_context(dialer: &net::Dialer) -> (context::Context, string, string) -> (net::Conn, Error) {
    return dialer.dial_context
}

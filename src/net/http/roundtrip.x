// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !js

// Translated from go1.27.5 src/net/http/roundtrip.go
module http

import unsafe as _

// RoundTrip should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/erda-project/erda-infra
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname bad_round_trip net/http.(*Transport).RoundTrip
extern function bad_round_trip(_: &Transport, _: &Request) -> (&Response, Error)

// Transport.round_trip implements the `RoundTripper` interface.
// For higher-level HTTP client support (such as handling of cookies
// and redirects), see `get`, `post`, and the `Client` type.
// Like the RoundTripper interface, the error types returned
// by RoundTrip are unspecified.
export function (mutable t: &Transport).round_trip(req: &Request) -> (&Response, Error) {
    if t == nil {
        panic("transport is nil")
    }
    return t.round_trip_inner(req)
}

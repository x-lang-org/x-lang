// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/go.go
module obj

export function nopout(mutable p: &Prog) {
    p.as = ANOP
    p.scond = 0
    p.from = Addr {}
    p.rest_args = nil
    p.reg = 0
    p.to = Addr {}
}

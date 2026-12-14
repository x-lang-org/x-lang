// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// res_nsearch, for cgo systems where that's available.
//go:build cgo && !netgo && unix && !(darwin || linux || openbsd)

// Translated from go1.27.5 src/net/cgo_unix_cgo_resn.go
module net

import "C" as c

alias C_struct___res_state = c::Struct___res_state

function c_res_ninit(state: &C_struct___res_state) -> Error {
    let (_, err) = c::res_ninit(state)
    return err
}

function c_res_nclose(state: &C_struct___res_state) {
    c::res_nclose(state)
}

function c_res_nsearch(state: &C_struct___res_state, dname: &C_char, class_val: integer, typ: integer, ans: &C_uchar, anslen: integer) -> integer {
    let x = c::res_nsearch(state, dname, c::int_val(class_val), c::int_val(typ), ans, c::int_val(anslen))
    return x as integer
}

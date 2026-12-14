// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// res_search, for cgo systems where that is thread-safe.
//go:build cgo && !netgo && (linux || openbsd)

// Translated from go1.27.5 src/net/cgo_unix_cgo_res.go
module net

import "C" as c

alias C_struct___res_state = struct {}

function c_res_ninit(state: &C_struct___res_state) -> Error {
    return nil
}

function c_res_nclose(state: &C_struct___res_state) {
    return
}

function c_res_nsearch(state: &C_struct___res_state, dname: &C_char, class_val: integer, typ: integer, ans: &C_uchar, anslen: integer) -> integer {
    let x = c::res_search(dname, c::int_val(class_val), c::int_val(typ), ans, c::int_val(anslen))
    return x as integer
}

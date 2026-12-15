// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Issue 42580: cmd/cx: shifting identifier position in ast

module cxtest

import "C" as c
import unsafe

// Test variables
let mutable checked_pointer = ([byte]) { 1 }
let mutable double_pointer_checked = ([byte]) { 1 }
let mutable single_inner_pointer_checked = ([byte]) { 1 }

export function test_single_argument_cast() -> C::Int {
    let mutable retcode = C::func_with_char((((&checked_pointer[0]) as unsafe::Pointer) as (&C::Char)), (C::strarg as unsafe::Pointer))
    return retcode
}

export function test_single_argument_cast_rec_func_as_simple_arg() -> C::Int {
    let mutable retcode = C::func_with_char(((C::get_arr((((&single_inner_pointer_checked[0]) as unsafe::Pointer) as (&C::Char)), (C::strarg as unsafe::Pointer)) as unsafe::Pointer) as (&C::Char)), nil)
    return retcode
}

export function test_single_argument_cast_rec_func() -> C::Int {
    let mutable retcode = C::func_with_char(((C::get_arr((((&double_pointer_checked[0]) as unsafe::Pointer) as (&C::Char)), (C::strarg as unsafe::Pointer)) as unsafe::Pointer) as (&C::Char)), (C::strarg as unsafe::Pointer))
    return retcode
}

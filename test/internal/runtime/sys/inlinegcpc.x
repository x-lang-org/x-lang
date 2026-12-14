// errorcheck -0 -+ -p=internal/runtime/sys -m
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/internal/runtime/sys/inlinegcpc.x
module sys

import unsafe as _

//x:linkname get_caller_pc main.GetCallerPC
export extern function get_caller_pc() -> uintptr

//x:linkname get_caller_sp main.GetCallerSP
export extern function get_caller_sp() -> uintptr

function pc() -> uintptr {
    return get_caller_pc() + 1
}

function cpc() -> uintptr {
    return pc() + 2
}

function sp() -> uintptr {
    return get_caller_sp() + 3
}

function csp() -> uintptr {
    return sp() + 4
}

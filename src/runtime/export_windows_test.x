// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Export guts for testing.

// Translated from go1.27.5 src/runtime/export_windows_test.go
module runtime

import internal.runtime.syscall.windows
import unsafe

export let os_yield_inner = osyield

export let time_begin_period_ret_value = &time_begin_period_ret_value_inner

export function number_of_processors() -> int32 {
    let mutable info = windows::SystemInfo {}
    stdcall(get_system_info, (&info) as unsafe::Pointer as uintptr)
    return info.number_of_processors as int32
}

export function get_caller_fp() -> uintptr {
    return getcallerfp()
}

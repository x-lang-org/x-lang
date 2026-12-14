// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Export guts for testing.

// X 0.0.1 — src/runtime/export_windows_test.x
module runtime

import internal.runtime.syscall.windows
import unsafe

//x:linkname os_yield_inner runtime.OsYield
export let os_yield_inner = osyield

//x:linkname time_begin_period_ret_value runtime.TimeBeginPeriodRetValue
export let time_begin_period_ret_value = &time_begin_period_ret_value_inner

//x:linkname number_of_processors runtime.NumberOfProcessors
export function number_of_processors() -> int32 {
    let mutable info = windows::SystemInfo {}
    stdcall(get_system_info, (&info) as unsafe::Pointer as uintptr)
    return info.number_of_processors as int32
}

//x:linkname get_caller_fp runtime.GetCallerFp
export function get_caller_fp() -> uintptr {
    return getcallerfp()
}

// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Export debuglog guts for testing.

// Translated from go1.27.5 src/runtime/export_debuglog_test.go
module runtime

import unsafe as _

export const DLOG_ENABLED = DLOG_ENABLED_inner

export const DEBUG_LOG_BYTES = DEBUG_LOG_BYTES_inner

export const DEBUG_LOG_STRING_LIMIT = DEBUG_LOG_STRING_LIMIT_inner

export alias Dlogger = DloggerImpl

//go:linkname dlog runtime.Dlog
export function dlog() -> &Dlogger {
    return dlog_impl()
}

export function (mutable l: &DloggerImpl).end() {
    l.end_inner()
}

export function (mutable l: &DloggerImpl).b(x: boolean) -> &DloggerImpl {
    return l.b_inner(x)
}

export function (mutable l: &DloggerImpl).i(x: integer) -> &DloggerImpl {
    return l.i_inner(x)
}

export function (mutable l: &DloggerImpl).i16(x: int16) -> &DloggerImpl {
    return l.i16_inner(x)
}

export function (mutable l: &DloggerImpl).u64(x: uint64) -> &DloggerImpl {
    return l.u64_inner(x)
}

export function (mutable l: &DloggerImpl).hex(x: uint64) -> &DloggerImpl {
    return l.hex_inner(x)
}

export function (mutable l: &DloggerImpl).p(x: any) -> &DloggerImpl {
    return l.p_inner(x)
}

export function (mutable l: &DloggerImpl).s(x: string) -> &DloggerImpl {
    return l.s_inner(x)
}

export function (mutable l: &DloggerImpl).pc(x: uintptr) -> &DloggerImpl {
    return l.pc_inner(x)
}

//go:linkname dump_debug_log runtime.DumpDebugLog
export function dump_debug_log() -> string {
    let mutable gp = getg_inner()
    gp.writebuf = ([byte])::with_capacity(1 << 20)
    print_debug_log_impl()
    let buf = gp.writebuf
    gp.writebuf = nil
    return buf as string
}

//go:linkname reset_debug_log runtime.ResetDebugLog
export function reset_debug_log() {
    let stw = stop_the_world(STW_FOR_TEST_RESET_DEBUG_LOG)
    {
        let mutable l = all_dloggers
        while l != nil {
            l.w.write = 0
            (l.w.tick, l.w.nano) = (0, 0)
            (l.w.r.begin, l.w.r.end) = (0, 0)
            (l.w.r.tick, l.w.r.nano) = (0, 0)
            l = l.all_link
        }
    }
    start_the_world(stw)
}

//go:linkname count_debug_log runtime.CountDebugLog
export function count_debug_log() -> integer {
    let stw = stop_the_world(STW_FOR_TEST_RESET_DEBUG_LOG)
    let mutable i = 0
    {
        let mutable l = all_dloggers
        while l != nil {
            i += 1
            l = l.all_link
        }
    }
    start_the_world(stw)
    return i
}

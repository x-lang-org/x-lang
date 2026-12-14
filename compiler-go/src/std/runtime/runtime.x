module std.runtime

import std.unsafe

export const GOOS = GoGOOS
export const GOARCH = GoGOARCH

export let mutable mem_profile_rate: integer = 524288

export interface Error {
    function error() -> string
    function runtime_error()
}

export struct TypeAssertionError {
    interface_string: string,
    concrete_string: string,
    asserted_string: string,
    missing_method: string,
}

export function (e: &TypeAssertionError).runtime_error() {}

export function (e: &TypeAssertionError).error() -> string {
    return "interface conversion: " + e.interface_string + " is " + e.concrete_string + ", not " + e.asserted_string
}

export struct Frame {
    export pc: uintptr,
    export function: string,
    export file: string,
    export line: integer,
    export entry: uintptr,
}

export struct Frames {
    inner: &GoFrames,
}

export function callers_frames(callers: [uintptr]) -> &Frames {
    return &Frames { inner: GoCallersFrames(callers) }
}

export function (mutable f: &Frames).next() -> (Frame, boolean) {
    if f == nil or f.inner == nil {
        return (Frame {}, false)
    }
    let (gf, more) = f.inner.Next()
    return (Frame {
        pc: gf.PC,
        function: gf.Function,
        file: gf.File,
        line: gf.Line,
        entry: gf.Entry,
    }, more)
}

export struct Func {
    inner: &GoFunc,
}

export function func_for_pc(pc: uintptr) -> &Func {
    let gf = GoFuncForPC(pc)
    if gf == nil {
        return nil
    }
    return &Func { inner: gf }
}

export function (f: &Func).name() -> string {
    if f == nil {
        return ""
    }
    return f.inner.Name()
}

export function (f: &Func).entry() -> uintptr {
    if f == nil {
        return 0
    }
    return f.inner.Entry()
}

export function (f: &Func).file_line(pc: uintptr) -> (string, integer) {
    if f == nil {
        return ("", 0)
    }
    return f.inner.FileLine(pc)
}

export struct MemStats {
    export alloc: uint64,
    export total_alloc: uint64,
    export sys: uint64,
    export lookups: uint64,
    export mallocs: uint64,
    export frees: uint64,
    export heap_alloc: uint64,
    export heap_sys: uint64,
    export heap_idle: uint64,
    export heap_inuse: uint64,
    export heap_released: uint64,
    export heap_objects: uint64,
}

export function read_mem_stats(mutable m: &MemStats) {
    GoReadMemStats(m as unsafe::Pointer)
}

export function version() -> string { return GoVersion() }
export function gomaxprocs(n: integer) -> integer { return GoGOMAXPROCS(n) }
export function num_cpu() -> integer { return GoNumCPU() }
export function num_goroutine() -> integer { return GoNumGoroutine() }
export function gosched() { GoGosched() }
export function goexit() { GoGoexit() }
export function gc() { GoGC() }
export function keep_alive(x: any) { GoKeepAlive(x) }
export function set_finalizer(obj: any, finalizer: any) { GoSetFinalizer(obj, finalizer) }
export function lock_os_thread() { GoLockOSThread() }
export function unlock_os_thread() { GoUnlockOSThread() }
export function caller(skip: integer) -> (uintptr, string, integer, boolean) { return GoCaller(skip) }
export function callers(skip: integer, pc: [uintptr]) -> integer { return GoCallers(skip, pc) }
export function stack(buf: [byte], all: boolean) -> integer { return GoStack(buf, all) }
export function nanotime() -> int64 { return GoNanotime() }
export function set_block_profile_rate(rate: integer) { GoSetBlockProfileRate(rate) }
export function set_mutex_profile_fraction(rate: integer) -> integer { return GoSetMutexProfileFraction(rate) }

module std.internal.runtime.syscall.windows

@target(platform is windows)
export function std_call(fn: &StdCallInfo) -> uint32 {
    return 0
}

@target(platform is windows)
function asmstdcall(fn: &StdCallInfo) {}

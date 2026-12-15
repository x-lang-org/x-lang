// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/internal/objabi/funcid.x
module objabi

import internal.abi
import strings

let func_i_ds: {string: abi::FuncID} = {
    "abort": abi::FUNC_ID_ABORT,
    "asmcgocall": abi::FUNC_ID_ASMCGOCALL,
    "asyncPreempt": abi::FUNC_ID_ASYNC_PREEMPT,
    "cgocallback": abi::FUNC_ID_CGOCALLBACK,
    "corostart": abi::FUNC_ID_COROSTART,
    "debugCallV2": abi::FUNC_ID_DEBUG_CALL_V2,
    "gcBgMarkWorker": abi::FUNC_ID_GC_BG_MARK_WORKER,
    "rt0_go": abi::FUNC_ID_RT0_GO,
    "goexit": abi::FUNC_ID_GOEXIT,
    "gogo": abi::FUNC_ID_GOGO,
    "gopanic": abi::FUNC_ID_GOPANIC,
    "handleAsyncEvent": abi::FUNC_ID_HANDLE_ASYNC_EVENT,
    "main": abi::FUNC_ID_RUNTIME_MAIN,
    "mcall": abi::FUNC_ID_MCALL,
    "morestack": abi::FUNC_ID_MORESTACK,
    "mstart": abi::FUNC_ID_MSTART,
    "panicwrap": abi::FUNC_ID_PANICWRAP,
    "runFinalizers": abi::FUNC_ID_RUN_FINALIZERS,
    "runCleanups": abi::FUNC_ID_RUN_CLEANUPS,
    "sigpanic": abi::FUNC_ID_SIGPANIC,
    "systemstack_switch": abi::FUNC_ID_SYSTEMSTACK_SWITCH,
    "systemstack": abi::FUNC_ID_SYSTEMSTACK,
    "deferreturn": abi::FUNC_ID_WRAPPER,
}

// Get the function ID for the named function in the named file.
// The function should be package-qualified.
export function get_func_id(name: string, is_wrapper: boolean) -> abi::FuncID {
    if is_wrapper {
        return abi::FUNC_ID_WRAPPER
    }
    if strings::has_prefix(name, "runtime.") {
        {
            let (id, ok) = func_i_ds[name["runtime.".length()..]]
            if ok {
                return id
            }
        }
    }
    return abi::FUNC_ID_NORMAL
}

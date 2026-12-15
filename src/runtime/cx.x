// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/cx.x
module runtime

import unsafe

let mutable cx_init: unsafe::Pointer

let mutable cx_thread_start: unsafe::Pointer

let mutable cx_sys_thread_create: unsafe::Pointer

let mutable cx_notify_runtime_init_done: unsafe::Pointer

let mutable cx_callers: unsafe::Pointer

let mutable cx_set_traceback_functions: unsafe::Pointer

let mutable cx_call_traceback_function: unsafe::Pointer

let mutable cx_call_symbolizer_function: unsafe::Pointer

let mutable cx_yield: unsafe::Pointer

let mutable cx_pthread_key_created: unsafe::Pointer

let mutable cx_bindm: unsafe::Pointer

let mutable cx_getstackbound: unsafe::Pointer

// iscx is set to true by the runtime/cx package
// iscx should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/ebitengine/purego
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname iscx runtime.iscx
let mutable iscx: boolean

// set_crosscall2 is set by the runtime/cx package
// set_crosscall2 should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/ebitengine/purego
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname set_crosscall2 runtime.set_crosscall2
let mutable set_crosscall2: () -> unit

//x:linkname cx_has_extra_m runtime.cxHasExtraM
// cx_has_extra_m is set on startup when an extra M is created for cx.
// The extra M must be created before any C/C++ code calls cxcallback.
let mutable cx_has_extra_m: boolean

// cx_use is called by cx-generated code (using go:linkname to get at
// an unexported name). The calls serve two purposes:
// 1) they are opaque to escape analysis, so the argument is considered to
// escape to the heap.
// 2) they keep the argument alive until the call site; the call is emitted after
// the end of the (presumed) use of the argument by C.
// cxUse should not actually be called (see cxAlwaysFalse).
function cx_use(_: any) {
    throw("cxUse should not be called")
}

// cx_keep_alive is called by cx-generated code (using go:linkname to get at
// an unexported name). This call keeps its argument alive until the call site;
// cx emits the call after the last possible use of the argument by C code.
// cxKeepAlive is marked in the cx-generated code as //go:noescape, so
// unlike cxUse it does not force the argument to escape to the heap.
// This is used to implement the #cx noescape directive.
function cx_keep_alive(_: any) {
    throw("cxKeepAlive should not be called")
}

// cx_always_false is a boolean value that is always false.
// The cx-generated code says if cxAlwaysFalse { cxUse(p) },
// or if cxAlwaysFalse { cxKeepAlive(p) }.
// The compiler cannot see that cxAlwaysFalse is always false,
// so it emits the test and keeps the call, giving the desired
// escape/alive analysis result. The test is cheaper than the call.
let mutable cx_always_false: boolean

//x:linkname cx_yield_inner runtime.cx_yield
let cx_yield_inner = &cx_yield

function cx_no_callback(v: boolean) {
    let mutable g = getg_inner()
    if g.nocxcallback and v {
        panic("runtime: unexpected setting cxNoCallback")
    }
    g.nocxcallback = v
}

//x:cx_export_static main
//x:linkname cx_init _cx_init
//x:linkname cx_thread_start _cx_thread_start
//x:linkname cx_sys_thread_create _cx_sys_thread_create
//x:linkname cx_notify_runtime_init_done _cx_notify_runtime_init_done
//x:linkname cx_callers _cx_callers
//x:linkname cx_set_traceback_functions _cx_set_traceback_functions
//x:linkname cx_call_traceback_function _cx_call_traceback_function
//x:linkname cx_call_symbolizer_function _cx_call_symbolizer_function
//x:linkname cx_yield _cx_yield
//x:linkname cx_pthread_key_created _cx_pthread_key_created
//x:linkname cx_bindm _cx_bindm
//x:linkname cx_getstackbound _cx_getstackbound

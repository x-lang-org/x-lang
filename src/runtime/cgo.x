// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/cgo.x
module runtime

import unsafe

let mutable cgo_init: unsafe::Pointer

let mutable cgo_thread_start: unsafe::Pointer

let mutable cgo_sys_thread_create: unsafe::Pointer

let mutable cgo_notify_runtime_init_done: unsafe::Pointer

let mutable cgo_callers: unsafe::Pointer

let mutable cgo_set_traceback_functions: unsafe::Pointer

let mutable cgo_call_traceback_function: unsafe::Pointer

let mutable cgo_call_symbolizer_function: unsafe::Pointer

let mutable cgo_yield: unsafe::Pointer

let mutable cgo_pthread_key_created: unsafe::Pointer

let mutable cgo_bindm: unsafe::Pointer

let mutable cgo_getstackbound: unsafe::Pointer

// iscgo is set to true by the runtime/cgo package
// iscgo should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/ebitengine/purego
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname iscgo runtime.iscgo
let mutable iscgo: boolean

// set_crosscall2 is set by the runtime/cgo package
// set_crosscall2 should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/ebitengine/purego
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname set_crosscall2 runtime.set_crosscall2
let mutable set_crosscall2: () -> unit

//x:linkname cgo_has_extra_m runtime.cgoHasExtraM
// cgo_has_extra_m is set on startup when an extra M is created for cgo.
// The extra M must be created before any C/C++ code calls cgocallback.
let mutable cgo_has_extra_m: boolean

// cgo_use is called by cgo-generated code (using go:linkname to get at
// an unexported name). The calls serve two purposes:
// 1) they are opaque to escape analysis, so the argument is considered to
// escape to the heap.
// 2) they keep the argument alive until the call site; the call is emitted after
// the end of the (presumed) use of the argument by C.
// cgoUse should not actually be called (see cgoAlwaysFalse).
function cgo_use(_: any) {
    throw("cgoUse should not be called")
}

// cgo_keep_alive is called by cgo-generated code (using go:linkname to get at
// an unexported name). This call keeps its argument alive until the call site;
// cgo emits the call after the last possible use of the argument by C code.
// cgoKeepAlive is marked in the cgo-generated code as //go:noescape, so
// unlike cgoUse it does not force the argument to escape to the heap.
// This is used to implement the #cgo noescape directive.
function cgo_keep_alive(_: any) {
    throw("cgoKeepAlive should not be called")
}

// cgo_always_false is a boolean value that is always false.
// The cgo-generated code says if cgoAlwaysFalse { cgoUse(p) },
// or if cgoAlwaysFalse { cgoKeepAlive(p) }.
// The compiler cannot see that cgoAlwaysFalse is always false,
// so it emits the test and keeps the call, giving the desired
// escape/alive analysis result. The test is cheaper than the call.
let mutable cgo_always_false: boolean

//x:linkname cgo_yield_inner runtime.cgo_yield
let cgo_yield_inner = &cgo_yield

function cgo_no_callback(v: boolean) {
    let mutable g = getg_inner()
    if g.nocgocallback and v {
        panic("runtime: unexpected setting cgoNoCallback")
    }
    g.nocgocallback = v
}

//x:cgo_export_static main
//x:linkname cgo_init _cgo_init
//x:linkname cgo_thread_start _cgo_thread_start
//x:linkname cgo_sys_thread_create _cgo_sys_thread_create
//x:linkname cgo_notify_runtime_init_done _cgo_notify_runtime_init_done
//x:linkname cgo_callers _cgo_callers
//x:linkname cgo_set_traceback_functions _cgo_set_traceback_functions
//x:linkname cgo_call_traceback_function _cgo_call_traceback_function
//x:linkname cgo_call_symbolizer_function _cgo_call_symbolizer_function
//x:linkname cgo_yield _cgo_yield
//x:linkname cgo_pthread_key_created _cgo_pthread_key_created
//x:linkname cgo_bindm _cgo_bindm
//x:linkname cgo_getstackbound _cgo_getstackbound

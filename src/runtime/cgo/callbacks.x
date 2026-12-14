// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/cgo/callbacks.x
module cgo

import unsafe

//x:linkname runtime_cgo_panic_internal runtime._cgo_panic_internal
extern function runtime_cgo_panic_internal(p: &byte)

//x:linkname cgo_panic _cgo_panic
//x:cgo_export_static _cgo_panic
//x:cgo_export_dynamic _cgo_panic
function cgo_panic(a: &struct { cstr: &byte }) {
    runtime_cgo_panic_internal(a.cstr)
}

//x:cgo_import_static x_cgo_pthread_key_created
//x:linkname x_cgo_pthread_key_created x_cgo_pthread_key_created
//x:linkname cgo_pthread_key_created _cgo_pthread_key_created
let mutable x_cgo_pthread_key_created: byte

let cgo_pthread_key_created = &x_cgo_pthread_key_created

//x:cgo_import_static x_crosscall2_ptr
//x:linkname x_crosscall2_ptr x_crosscall2_ptr
//x:linkname crosscall2_ptr _crosscall2_ptr
let mutable x_crosscall2_ptr: byte

let crosscall2_ptr = &x_crosscall2_ptr

//x:linkname set_crosscall2_inner runtime/cgo.set_crosscall2
// Set the x_crosscall2_ptr C function pointer variable point to crosscall2.
// It's for the runtime package to call at init time.
extern function set_crosscall2_inner()

//x:linkname set_crosscall2 runtime.set_crosscall2
let set_crosscall2 = set_crosscall2_inner

//x:cgo_import_static x_cgo_notify_runtime_init_done
//x:linkname x_cgo_notify_runtime_init_done x_cgo_notify_runtime_init_done
//x:linkname cgo_notify_runtime_init_done _cgo_notify_runtime_init_done
let mutable x_cgo_notify_runtime_init_done: byte

let cgo_notify_runtime_init_done = &x_cgo_notify_runtime_init_done

//x:cgo_import_static x_cgo_set_traceback_functions
//x:linkname x_cgo_set_traceback_functions x_cgo_set_traceback_functions
//x:linkname cgo_set_traceback_functions _cgo_set_traceback_functions
let mutable x_cgo_set_traceback_functions: byte

let cgo_set_traceback_functions = &x_cgo_set_traceback_functions

//x:cgo_import_static x_cgo_call_traceback_function
//x:linkname x_cgo_call_traceback_function x_cgo_call_traceback_function
//x:linkname cgo_call_traceback_function _cgo_call_traceback_function
let mutable x_cgo_call_traceback_function: byte

let cgo_call_traceback_function = &x_cgo_call_traceback_function

//x:cgo_import_static x_cgo_call_symbolizer_function
//x:linkname x_cgo_call_symbolizer_function x_cgo_call_symbolizer_function
//x:linkname cgo_call_symbolizer_function _cgo_call_symbolizer_function
let mutable x_cgo_call_symbolizer_function: byte

let cgo_call_symbolizer_function = &x_cgo_call_symbolizer_function

//x:cgo_import_static _cgo_yield
//x:linkname cgo_yield _cgo_yield
let mutable cgo_yield: unsafe::Pointer

//x:cgo_export_static crosscall2
//x:cgo_export_dynamic crosscall2
//x:cgo_export_static _cgo_topofstack
//x:cgo_export_dynamic _cgo_topofstack

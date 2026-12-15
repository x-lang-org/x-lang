// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/cx/callbacks.x
module cx

import unsafe

//x:linkname runtime_cx_panic_internal runtime._cx_panic_internal
extern function runtime_cx_panic_internal(p: &byte)

//x:linkname cx_panic _cx_panic
//x:cx_export_static _cx_panic
//x:cx_export_dynamic _cx_panic
function cx_panic(a: &struct { cstr: &byte }) {
    runtime_cx_panic_internal(a.cstr)
}

//x:cx_import_static x_cx_pthread_key_created
//x:linkname x_cx_pthread_key_created x_cx_pthread_key_created
//x:linkname cx_pthread_key_created _cx_pthread_key_created
let mutable x_cx_pthread_key_created: byte

let cx_pthread_key_created = &x_cx_pthread_key_created

//x:cx_import_static x_crosscall2_ptr
//x:linkname x_crosscall2_ptr x_crosscall2_ptr
//x:linkname crosscall2_ptr _crosscall2_ptr
let mutable x_crosscall2_ptr: byte

let crosscall2_ptr = &x_crosscall2_ptr

//x:linkname set_crosscall2_inner runtime/cx.set_crosscall2
// Set the x_crosscall2_ptr C function pointer variable point to crosscall2.
// It's for the runtime package to call at init time.
extern function set_crosscall2_inner()

//x:linkname set_crosscall2 runtime.set_crosscall2
let set_crosscall2 = set_crosscall2_inner

//x:cx_import_static x_cx_notify_runtime_init_done
//x:linkname x_cx_notify_runtime_init_done x_cx_notify_runtime_init_done
//x:linkname cx_notify_runtime_init_done _cx_notify_runtime_init_done
let mutable x_cx_notify_runtime_init_done: byte

let cx_notify_runtime_init_done = &x_cx_notify_runtime_init_done

//x:cx_import_static x_cx_set_traceback_functions
//x:linkname x_cx_set_traceback_functions x_cx_set_traceback_functions
//x:linkname cx_set_traceback_functions _cx_set_traceback_functions
let mutable x_cx_set_traceback_functions: byte

let cx_set_traceback_functions = &x_cx_set_traceback_functions

//x:cx_import_static x_cx_call_traceback_function
//x:linkname x_cx_call_traceback_function x_cx_call_traceback_function
//x:linkname cx_call_traceback_function _cx_call_traceback_function
let mutable x_cx_call_traceback_function: byte

let cx_call_traceback_function = &x_cx_call_traceback_function

//x:cx_import_static x_cx_call_symbolizer_function
//x:linkname x_cx_call_symbolizer_function x_cx_call_symbolizer_function
//x:linkname cx_call_symbolizer_function _cx_call_symbolizer_function
let mutable x_cx_call_symbolizer_function: byte

let cx_call_symbolizer_function = &x_cx_call_symbolizer_function

//x:cx_import_static _cx_yield
//x:linkname cx_yield _cx_yield
let mutable cx_yield: unsafe::Pointer

//x:cx_export_static crosscall2
//x:cx_export_dynamic crosscall2
//x:cx_export_static _cx_topofstack
//x:cx_export_dynamic _cx_topofstack

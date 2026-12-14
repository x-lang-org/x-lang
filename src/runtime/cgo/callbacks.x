// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/cgo/callbacks.go
module cgo

import unsafe

//go:linkname _runtime_cgo_panic_internal runtime._cgo_panic_internal
extern function runtime_cgo_panic_internal(p: &byte)

//go:linkname _cgo_panic _cgo_panic
//go:cgo_export_static _cgo_panic
//go:cgo_export_dynamic _cgo_panic
function cgo_panic(a: &struct { cstr: &byte }) {
    runtime_cgo_panic_internal(a.cstr)
}

//go:cgo_import_static x_cgo_pthread_key_created
//go:linkname x_cgo_pthread_key_created x_cgo_pthread_key_created
//go:linkname _cgo_pthread_key_created _cgo_pthread_key_created
let mutable x_cgo_pthread_key_created: byte = 0

let cgo_pthread_key_created = &x_cgo_pthread_key_created

//go:cgo_import_static x_crosscall2_ptr
//go:linkname x_crosscall2_ptr x_crosscall2_ptr
//go:linkname _crosscall2_ptr _crosscall2_ptr
let mutable x_crosscall2_ptr: byte = 0

let crosscall2_ptr = &x_crosscall2_ptr

// Set the x_crosscall2_ptr C function pointer variable point to crosscall2.
// It's for the runtime package to call at init time.
extern function set_crosscall2_inner()

//go:linkname _set_crosscall2 runtime.set_crosscall2
let set_crosscall2 = set_crosscall2_inner

//go:cgo_import_static x_cgo_notify_runtime_init_done
//go:linkname x_cgo_notify_runtime_init_done x_cgo_notify_runtime_init_done
//go:linkname _cgo_notify_runtime_init_done _cgo_notify_runtime_init_done
let mutable x_cgo_notify_runtime_init_done: byte = 0

let cgo_notify_runtime_init_done = &x_cgo_notify_runtime_init_done

//go:cgo_import_static x_cgo_set_traceback_functions
//go:linkname x_cgo_set_traceback_functions x_cgo_set_traceback_functions
//go:linkname _cgo_set_traceback_functions _cgo_set_traceback_functions
let mutable x_cgo_set_traceback_functions: byte = 0

let cgo_set_traceback_functions = &x_cgo_set_traceback_functions

//go:cgo_import_static x_cgo_call_traceback_function
//go:linkname x_cgo_call_traceback_function x_cgo_call_traceback_function
//go:linkname _cgo_call_traceback_function _cgo_call_traceback_function
let mutable x_cgo_call_traceback_function: byte = 0

let cgo_call_traceback_function = &x_cgo_call_traceback_function

//go:cgo_import_static x_cgo_call_symbolizer_function
//go:linkname x_cgo_call_symbolizer_function x_cgo_call_symbolizer_function
//go:linkname _cgo_call_symbolizer_function _cgo_call_symbolizer_function
let mutable x_cgo_call_symbolizer_function: byte = 0

let cgo_call_symbolizer_function = &x_cgo_call_symbolizer_function

//go:cgo_import_static _cgo_yield
//go:linkname _cgo_yield _cgo_yield
let mutable cgo_yield: unsafe::Pointer = nil

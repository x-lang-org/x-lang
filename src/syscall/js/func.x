// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm

// Translated from go1.27.5 src/syscall/js/func.go
module js

import internal.synctest
import sync
import unsafe as _

//go:linkname funcs_mu syscall/js.funcsMu
let mutable funcs_mu: sync::Mutex

let mutable funcs = ({uint32: (Value, [Value]) -> any})::new()

//go:linkname next_func_id syscall/js.nextFuncID
let mutable next_func_id: uint32 = 1

// Func is a wrapped Go function to be called by JavaScript.
export struct Func {
    export value: Value,
    bubble: &synctest::Bubble,
    id: uint32,
}

export function (self_recv: Func).bool() -> boolean {
    return self_recv.value.bool()
}

export function (self_recv: Func).call(m: string, args: any...) -> Value {
    return self_recv.value.call(m, args...)
}

export function (self_recv: Func).delete(p: string) {
    self_recv.value.delete(p)
}

export function (self_recv: Func).equal(w: Value) -> boolean {
    return self_recv.value.equal(w)
}

export function (self_recv: Func).float() -> float {
    return self_recv.value.float()
}

export function (self_recv: Func).get(p: string) -> Value {
    return self_recv.value.get(p)
}

export function (self_recv: Func).index(i: integer) -> Value {
    return self_recv.value.index(i)
}

export function (self_recv: Func).instance_of(t: Value) -> boolean {
    return self_recv.value.instance_of(t)
}

export function (self_recv: Func).int() -> integer {
    return self_recv.value.int()
}

export function (self_recv: Func).invoke(args: any...) -> Value {
    return self_recv.value.invoke(args...)
}

export function (self_recv: Func).is_nan() -> boolean {
    return self_recv.value.is_nan()
}

export function (self_recv: Func).is_null() -> boolean {
    return self_recv.value.is_null()
}

export function (self_recv: Func).is_undefined() -> boolean {
    return self_recv.value.is_undefined()
}

export function (self_recv: Func).length() -> integer {
    return self_recv.value.length()
}

export function (self_recv: Func).new(args: any...) -> Value {
    return self_recv.value.new(args...)
}

export function (self_recv: Func).set(p: string, x: any) {
    self_recv.value.set(p, x)
}

export function (self_recv: Func).set_index(i: integer, x: any) {
    self_recv.value.set_index(i, x)
}

export function (self_recv: Func).string() -> string {
    return self_recv.value.string()
}

export function (self_recv: Func).truthy() -> boolean {
    return self_recv.value.truthy()
}

export function (self_recv: Func).type() -> Type {
    return self_recv.value.type()
}

function (self_recv: Func).float_inner(method: string) -> float {
    return self_recv.value.float_inner(method)
}

function (self_recv: Func).is_number() -> boolean {
    return self_recv.value.is_number()
}

//go:linkname func_of syscall/js.FuncOf
// func_of returns a function to be used by JavaScript.
// The Go function fn is called with the value of JavaScript's "this" keyword and the
// arguments of the invocation. The return value of the invocation is
// the result of the Go function mapped back to JavaScript according to ValueOf.
// Invoking the wrapped Go function from JavaScript will
// pause the event loop and spawn a new task.
// Other wrapped functions which are triggered during a call from Go to JavaScript
// get executed on the same task.
// As a consequence, if one wrapped function blocks, JavaScript's event loop
// is blocked until that function returns. Hence, calling any async JavaScript
// API, which requires the event loop, like fetch (http.Client), will cause an
// immediate deadlock. Therefore a blocking function should explicitly start a
// new task.
// Func.Release must be called to free up resources when the function will not be invoked any more.
export function func_of(mutable fn: (Value, [Value]) -> any) -> Func {
    funcs_mu.lock()
    let id = next_func_id
    next_func_id += 1
    let mutable bubble = synctest::acquire()
    if bubble != nil {
        let orig_fn = fn
        fn = function(this: Value, args: [Value]) -> any {
            let mutable r: any = nil
            bubble.run(function() {
                r = orig_fn(this, args)
            })
            return r
        }
    }
    funcs[id] = fn
    funcs_mu.unlock()
    return Func { id: id, bubble: bubble, value: js_go.call("_makeFuncWrapper", id) }
}

// Func.release frees up resources allocated for the function.
// The function must not be invoked after calling Release.
// It is allowed to call Release while the function is still running.
export function (mutable c: Func).release() {
    c.bubble.release()
    funcs_mu.lock()
    funcs.remove(c.id)
    funcs_mu.unlock()
}

//go:linkname set_event_handler syscall/js.setEventHandler
// set_event_handler is defined in the runtime package.
extern function set_event_handler(fn: () -> boolean)

function init() {
    set_event_handler(handle_event)
}

//go:linkname handle_event syscall/js.handleEvent
// handle_event retrieves the pending event (window._pendingEvent) and calls the js.Func on it.
// It returns true if an event was handled.
function handle_event() -> boolean {
    let cb = js_go.get("_pendingEvent")
    if cb.is_null() {
        return false
    }
    js_go.set("_pendingEvent", null())
    let id = cb.get("id").int() as uint32
    if id == 0 {
        wait race {
        }
    }
    funcs_mu.lock()
    let (f, ok) = funcs[id]
    funcs_mu.unlock()
    if not ok {
        global().get("console").call("error", "call to released function")
        return true
    }
    let this = cb.get("this")
    let args_obj = cb.get("args")
    let mutable args = ([Value])::with_length(args_obj.length())
    for i in 0..<args.length() {
        args[i] = args_obj.index(i)
    }
    let result = f(this, args)
    cb.set("result", result)
    return true
}

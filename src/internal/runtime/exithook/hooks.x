// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package exithook provides limited support for on-exit cleanup.
//
// CAREFUL! The expectation is that Add should only be called
// from a safe context (e.g. not an error/panic path or signal
// handler, preemption enabled, allocation allowed, write barriers
// allowed, etc), and that the exit function F will be invoked under
// similar circumstances. That is to say, we are expecting that F
// uses normal / high-level Go code as opposed to one of the more
// restricted dialects used for the trickier parts of the runtime.

// Translated from go1.27.5 src/internal/runtime/exithook/hooks.go
module exithook

import internal.runtime.atomic
import unsafe as _

// A Hook is a function to be run at program termination
// (when someone invokes os.Exit, or when main.main returns).
// Hooks are run in reverse order of registration:
// the first hook added is the last one run.
export struct Hook {
    export f: () -> unit,
    export run_on_failure: boolean,
}

let mutable locked: atomic::Int32

//go:linkname run_goid internal/runtime/exithook.runGoid
let mutable run_goid: atomic::Uint64

let mutable hooks: [Hook]

let mutable running: boolean

//go:linkname gosched internal/runtime/exithook.Gosched
// runtime sets these for us
export let mutable gosched: () -> unit

//go:linkname goid internal/runtime/exithook.Goid
export let mutable goid: () -> uint64

//go:linkname throw internal/runtime/exithook.Throw
export let mutable throw: (string) -> unit

//go:linkname add internal/runtime/exithook.Add
// add adds a new exit hook.
export function add(h: Hook) {
    while not locked.compare_and_swap(0, 1) {
        gosched()
    }
    hooks = hooks.appending(h)
    locked.store(0)
}

//go:linkname run internal/runtime/exithook.Run
// run runs the exit hooks.
// If an exit hook panics, Run will throw with the panic on the stack.
// If an exit hook invokes exit in the same task, the task will throw.
// If an exit hook invokes exit in another task, that exit will block.
export function run(code: integer) {
    while not locked.compare_and_swap(0, 1) {
        if goid() == run_goid.load() {
            throw("exit hook invoked exit")
        }
        gosched()
    }
    defer locked.store(0)
    run_goid.store(goid())
    defer run_goid.store(0)
    defer function() {
        {
            let e = recover()
            if e != nil {
                throw("exit hook invoked panic")
            }
        }
    }()
    while hooks.length() > 0 {
        let h = hooks[hooks.length() - 1]
        hooks = hooks[..<hooks.length() - 1]
        if code != 0 and not h.run_on_failure {
            continue
        }
        h.f()
    }
}

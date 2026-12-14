// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/pprof/runtime.go
module pprof

import context
import runtime
import unsafe

//go:linkname runtime_frame_start_line runtime/pprof.runtime_FrameStartLine
// runtime_frame_start_line is defined in runtime/symtab.go.
//go:noescape
extern function runtime_frame_start_line(f: &runtime::Frame) -> integer

//go:linkname runtime_frame_symbol_name runtime/pprof.runtime_FrameSymbolName
// runtime_frame_symbol_name is defined in runtime/symtab.go.
//go:noescape
extern function runtime_frame_symbol_name(f: &runtime::Frame) -> string

//go:linkname runtime_expand_final_inline_frame runtime/pprof.runtime_expandFinalInlineFrame
// runtime_expand_final_inline_frame is defined in runtime/symtab.go.
extern function runtime_expand_final_inline_frame(stk: [uintptr]) -> [uintptr]

//go:linkname runtime_set_prof_label runtime/pprof.runtime_setProfLabel
// runtime_set_prof_label is defined in runtime/proflabel.go.
extern function runtime_set_prof_label(labels: unsafe::Pointer)

//go:linkname runtime_get_prof_label runtime/pprof.runtime_getProfLabel
// runtime_get_prof_label is defined in runtime/proflabel.go.
extern function runtime_get_prof_label() -> unsafe::Pointer

// runtime_goroutineleakcount is defined in runtime/proc.go.
extern function runtime_goroutineleakcount() -> integer

//go:linkname runtime_goroutine_leak_gc runtime/pprof.runtime_goroutineLeakGC
// runtime_goroutine_leak_gc is defined in runtime/mgc.go.
extern function runtime_goroutine_leak_gc()

//go:linkname set_goroutine_labels runtime/pprof.SetGoroutineLabels
// set_goroutine_labels sets the current task's labels to match ctx.
// A new task inherits the labels of the task that created it.
// This is a lower-level API than `do`, which should be used instead when possible.
export function set_goroutine_labels(ctx: context::Context) {
    let (ctx_labels, _) = try_as<&LabelMap>(ctx.value(LabelContextKey {}))
    runtime_set_prof_label(ctx_labels as unsafe::Pointer)
}

//go:linkname do runtime/pprof.Do
// do calls f with a copy of the parent context with the
// given labels added to the parent's label map.
// Goroutines spawned while executing f will inherit the augmented label-set.
// Each key/value pair in labels is inserted into the label map in the
// order provided, overriding any previous value for the same key.
// The augmented label map will be set for the duration of the call to f
// and restored once f returns.
export function do(mutable ctx: context::Context, labels: LabelSet, f: (context::Context) -> unit) {
    defer set_goroutine_labels(ctx)
    ctx = with_labels(ctx, labels)
    set_goroutine_labels(ctx)
    f(ctx)
}

// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/trace/viewer.go
module main

import fmt
import internal.trace
import internal.trace.traceviewer
import slices

// viewer_frames returns the frames of the stack of ev. The given frame slice is
// used to store the frames to reduce allocations.
function viewer_frames(stk: trace::Stack) -> [trace::StackFrame] {
    return slices::collect(stk.frames())
}

function viewer_g_state(state: trace::GoState, in_mark_assist: boolean) -> traceviewer::GState {
    when state is {
        trace::GO_UNDETERMINED => {
            return traceviewer::G_DEAD
        }
        trace::GO_NOT_EXIST => {
            return traceviewer::G_DEAD
        }
        trace::GO_RUNNABLE => {
            return traceviewer::G_RUNNABLE
        }
        trace::GO_RUNNING => {
            return traceviewer::G_RUNNING
        }
        trace::GO_WAITING => {
            if in_mark_assist {
                return traceviewer::G_WAITING_GC
            }
            return traceviewer::G_WAITING
        }
        trace::GO_SYSCALL => {
            return traceviewer::G_RUNNING
        }
        _ => {
            panic(fmt::sprintf("unknown GoState: %s", state.string()))
        }
    }
}

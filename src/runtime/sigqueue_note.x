// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The current implementation of notes on Darwin is not async-signal-safe,
// so on Darwin the sigqueue code uses different functions to wake up the
// signal_recv thread. This file holds the non-Darwin implementations of
// those functions. These functions will never be called.
//x:build !darwin && !plan9

// X 0.0.2 — src/runtime/sigqueue_note.x
module runtime

import unsafe as _

//x:linkname sig_note_setup runtime.sigNoteSetup
function sig_note_setup(_: &Note) {
    throw("sigNoteSetup")
}

//x:linkname sig_note_sleep runtime.sigNoteSleep
function sig_note_sleep(_: &Note) {
    throw("sigNoteSleep")
}

//x:linkname sig_note_wakeup runtime.sigNoteWakeup
function sig_note_wakeup(_: &Note) {
    throw("sigNoteWakeup")
}

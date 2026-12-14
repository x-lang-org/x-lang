// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The current implementation of notes on Darwin is not async-signal-safe,
// so on Darwin the sigqueue code uses different functions to wake up the
// signal_recv thread. This file holds the non-Darwin implementations of
// those functions. These functions will never be called.
//go:build !darwin && !plan9

// Translated from go1.27.5 src/runtime/sigqueue_note.go
module runtime

import unsafe as _

//go:linkname sig_note_setup runtime.sigNoteSetup
function sig_note_setup(_: &Note) {
    throw("sigNoteSetup")
}

//go:linkname sig_note_sleep runtime.sigNoteSleep
function sig_note_sleep(_: &Note) {
    throw("sigNoteSleep")
}

//go:linkname sig_note_wakeup runtime.sigNoteWakeup
function sig_note_wakeup(_: &Note) {
    throw("sigNoteWakeup")
}

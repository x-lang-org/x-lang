// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/net_plan9.go
module runtime

import unsafe as _

//go:linkname runtime_ignore_hangup internal/poll.runtime_ignoreHangup
function runtime_ignore_hangup() {
    getg().m.m_os.ignore_hangup = true
}

//go:linkname runtime_unignore_hangup internal/poll.runtime_unignoreHangup
function runtime_unignore_hangup(sig: string) {
    getg().m.m_os.ignore_hangup = false
}

//go:linkname ignored_note runtime.ignoredNote
function ignored_note(note: &byte) -> boolean {
    if note == nil {
        return false
    }
    if gostringnocopy(note) != "hangup" {
        return false
    }
    return getg().m.m_os.ignore_hangup
}

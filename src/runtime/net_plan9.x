// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/net_plan9.x
module runtime

import unsafe as _

//x:linkname runtime_ignore_hangup internal/poll.runtime_ignoreHangup
function runtime_ignore_hangup() {
    getg_inner().m.m_os.ignore_hangup = true
}

//x:linkname runtime_unignore_hangup internal/poll.runtime_unignoreHangup
function runtime_unignore_hangup(sig: string) {
    getg_inner().m.m_os.ignore_hangup = false
}

//x:linkname ignored_note runtime.ignoredNote
function ignored_note(note: &byte) -> boolean {
    if note == nil {
        return false
    }
    if gostringnocopy(note) != "hangup" {
        return false
    }
    return getg_inner().m.m_os.ignore_hangup
}

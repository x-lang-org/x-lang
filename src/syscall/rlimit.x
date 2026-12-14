// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/syscall/rlimit.go
module syscall

import sync.atomic
import unsafe as _

//go:linkname orig_rlimit_nofile syscall.origRlimitNofile
// origRlimitNofile, if non-nil, is the original soft RLIMIT_NOFILE.
let mutable orig_rlimit_nofile: atomic::Pointer<Rlimit>

// Some systems set an artificially low soft limit on open file count, for compatibility
// with code that uses select and its hard-coded maximum file descriptor
// (limited by the size of fd_set).
// Go does not use select, so it should not be subject to these limits.
// On some systems the limit is 256, which is very easy to run into,
// even in simple programs like gofmt when they parallelize walking
// a file tree.
// After a long discussion on go.dev/issue/46279, we decided the
// best approach was for Go to raise the limit unconditionally for itself,
// and then leave old software to set the limit back as needed.
// Code that really wants Go to leave the limit alone can set the hard limit,
// which Go of course has no choice but to respect.
function init() {
    let mutable lim = Rlimit {}
    {
        let err = getrlimit(RLIMIT_NOFILE, &lim)
        if err == nil and lim.max > 0 and lim.cur < lim.max - 1 {
            orig_rlimit_nofile.store(&lim)
            let mutable nlim = lim
            nlim.cur = nlim.max - 1
            adjust_file_limit(&nlim)
            setrlimit_inner(RLIMIT_NOFILE, &nlim)
        }
    }
}

//go:linkname setrlimit syscall.Setrlimit
export function setrlimit(resource: integer, rlim: &Rlimit) -> Error {
    if resource == RLIMIT_NOFILE {
        orig_rlimit_nofile.store(nil)
    }
    return setrlimit_inner(resource, rlim)
}

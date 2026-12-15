// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.2 — src/syscall/export_rlimit_test.x
module syscall

import sync.atomic
import unsafe as _

//x:linkname orig_rlimit_nofile syscall.OrigRlimitNofile
export function orig_rlimit_nofile() -> &Rlimit {
    return orig_rlimit_nofile_inner.load()
}

//x:linkname get_internal_orig_rlimit_nofile syscall.GetInternalOrigRlimitNofile
export function get_internal_orig_rlimit_nofile() -> &atomic::Pointer<Rlimit> {
    return &orig_rlimit_nofile_inner
}

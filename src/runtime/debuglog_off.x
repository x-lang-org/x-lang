// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !debuglog

// Translated from go1.27.5 src/runtime/debuglog_off.go
module runtime

import unsafe as _

const DLOG_ENABLED = false

alias Dlogger = DloggerFake

function dlog1() -> DloggerFake {
    return dlog_fake()
}

struct DlogPerM {}

//go:linkname get_cached_dlogger runtime.getCachedDlogger
function get_cached_dlogger() -> &DloggerImpl {
    return nil
}

//go:linkname put_cached_dlogger runtime.putCachedDlogger
function put_cached_dlogger(l: &DloggerImpl) -> boolean {
    return false
}

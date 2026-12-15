// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !debuglog

// X 0.0.3 — src/runtime/debuglog_off.x
module runtime

import unsafe as _

const DLOG_ENABLED_inner = false

alias Dlogger_inner = DloggerFake

function dlog1() -> DloggerFake {
    return dlog_fake()
}

struct DlogPerM {}

//x:linkname get_cached_dlogger runtime.getCachedDlogger
function get_cached_dlogger() -> &DloggerImpl {
    return nil
}

//x:linkname put_cached_dlogger runtime.putCachedDlogger
function put_cached_dlogger(l: &DloggerImpl) -> boolean {
    return false
}

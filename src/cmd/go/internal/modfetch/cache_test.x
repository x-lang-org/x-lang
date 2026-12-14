// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modfetch/cache_test.go
module modfetch

import context
import path.filepath
import testing

export function test_write_disk_cache(mutable t: &testing::T) {
    let ctx = context::background()
    let tmpdir = t.common.temp_dir()
    let err = write_disk_cache(ctx, filepath::join(tmpdir, "file"), "data" as [byte])
    if err != nil {
        t.common.fatal(err)
    }
}

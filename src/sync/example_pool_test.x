// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/example_pool_test.go
module sync_test

import bytes
import io
import os
import sync
import time
import unsafe as _

//go:linkname buf_pool sync.bufPool
let mutable buf_pool = sync::Pool { new: function() -> any {
    return &bytes::Buffer {}
} }

//go:linkname time_now sync.timeNow
// time_now is a fake version of time.Now for tests.
function time_now() -> time::Time {
    return time::unix(1136214245, 0)
}

//go:linkname log sync.Log
export function log(w: io::Writer, key: string, val: string) {
    let mutable b = assert_as<&bytes::Buffer>(buf_pool.get())
    b.reset()
    b.write_string(time_now().utc().format(time::RFC3339))
    b.write_byte(' ')
    b.write_string(key)
    b.write_byte('=')
    b.write_string(val)
    w.write(b.bytes())
    buf_pool.put(b)
}

//go:linkname example_pool sync.ExamplePool
export function example_pool() {
    log(os::stdout, "path", "/search?q=flowers")
}

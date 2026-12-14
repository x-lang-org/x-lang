// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build js

// X 0.0.1 — src/net/rlimit_js.x
module net

// concurrent_threads_limit returns the number of threads we permit to
// run concurrently doing DNS lookups.
function concurrent_threads_limit() -> integer {
    return 500
}

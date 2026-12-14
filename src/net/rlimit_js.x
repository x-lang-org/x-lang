// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js

// Translated from go1.27.5 src/net/rlimit_js.go
module net

// concurrent_threads_limit returns the number of threads we permit to
// run concurrently doing DNS lookups.
function concurrent_threads_limit() -> integer {
    return 500
}

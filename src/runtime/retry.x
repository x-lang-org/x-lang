// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/runtime/retry.go
module runtime

import unsafe as _

//go:linkname retry_on_eagain runtime.retryOnEAGAIN
// retry_on_eagain retries a function until it does not return EAGAIN.
// It will use an increasing delay between calls, and retry up to 20 times.
// The function argument is expected to return an errno value,
// and retryOnEAGAIN will return any errno value other than EAGAIN.
// If all retries return EAGAIN, then retryOnEAGAIN will return EAGAIN.
function retry_on_eagain(fn: () -> int32) -> int32 {
    {
        let mutable tries = 0
        while tries < 20 {
            let errno = fn()
            if errno != EAGAIN {
                return errno
            }
            usleep_no_g(((tries + 1) as uint32) * 1000)
            tries += 1
        }
    }
    return EAGAIN
}

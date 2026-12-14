// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/getrandom_linux_test.go
module unix_test

import internal.syscall.unix
import testing
import unsafe as _

//go:linkname benchmark_parallel_get_random internal/syscall/unix.BenchmarkParallelGetRandom
export function benchmark_parallel_get_random(mutable b: &testing::B) {
    b.set_bytes(4)
    b.run_parallel(function(mutable pb: &testing::PB) {
        let buf: [byte; 4] = ([byte; 4])::zero()
        while pb.next() {
            {
                let (_, err) = unix::get_random(buf[..], 0)
                if err != nil {
                    b.fatal(err)
                }
            }
        }
    })
}

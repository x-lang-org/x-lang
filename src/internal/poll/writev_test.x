// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/writev_test.go
module poll_test

import internal.poll
import reflect
import testing
import unsafe as _

//go:linkname test_consume internal/poll.TestConsume
export function test_consume(mutable t: &testing::T) {
    let tests: [struct { in: [[byte]], consume: int64, want: [[byte]] }] = [
        struct { in: [[byte]], consume: int64, want: [[byte]] } { in: ["foo" as [byte], "bar" as [byte]], consume: 0, want: ["foo" as [byte], "bar" as [byte]] },
        struct { in: [[byte]], consume: int64, want: [[byte]] } { in: ["foo" as [byte], "bar" as [byte]], consume: 2, want: ["o" as [byte], "bar" as [byte]] },
        struct { in: [[byte]], consume: int64, want: [[byte]] } { in: ["foo" as [byte], "bar" as [byte]], consume: 3, want: ["bar" as [byte]] },
        struct { in: [[byte]], consume: int64, want: [[byte]] } { in: ["foo" as [byte], "bar" as [byte]], consume: 4, want: ["ar" as [byte]] },
        struct { in: [[byte]], consume: int64, want: [[byte]] } { in: [nil, nil, nil, "bar" as [byte]], consume: 1, want: ["ar" as [byte]] },
        struct { in: [[byte]], consume: int64, want: [[byte]] } { in: [nil, nil, nil, "foo" as [byte]], consume: 0, want: ["foo" as [byte]] },
        struct { in: [[byte]], consume: int64, want: [[byte]] } { in: [nil, nil, nil], consume: 0, want: [] }
    ]
    for (i, tt) in tests {
        let mutable in = tt.in
        poll::consume(&in, tt.consume)
        if not reflect::deep_equal(in, tt.want) {
            t.errorf("%d. after consume(%d) = %+v, want %+v", i, tt.consume, in, tt.want)
        }
    }
}

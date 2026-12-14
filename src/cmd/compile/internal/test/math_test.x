// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/math_test.go
module test

import testing

export let mutable output: integer = 0

export function benchmark_div64_unsigned_small(b: &testing::B) {
    let mutable q = 1 as uint64
    {
        let mutable i = 1
        while i <= b.n {
            q = (q + (i as uint64)) / (i as uint64)
            i += 1
        }
    }
    output = q as integer
}

export function benchmark_div64_small(b: &testing::B) {
    let mutable q = 1 as int64
    {
        let mutable i = 1
        while i <= b.n {
            q = (q + (i as int64)) / (i as int64)
            i += 1
        }
    }
    output = q as integer
}

export function benchmark_div64_small_neg_divisor(b: &testing::B) {
    let mutable q = (-1) as int64
    {
        let mutable i = 1
        while i <= b.n {
            q = ((i as int64) - q) / -(i as int64)
            i += 1
        }
    }
    output = q as integer
}

export function benchmark_div64_small_neg_dividend(b: &testing::B) {
    let mutable q = (-1) as int64
    {
        let mutable i = 1
        while i <= b.n {
            q = -((i as int64) - q) / (i as int64)
            i += 1
        }
    }
    output = q as integer
}

export function benchmark_div64_small_neg_both(b: &testing::B) {
    let mutable q = 1 as int64
    {
        let mutable i = 1
        while i <= b.n {
            q = -((i as int64) + q) / -(i as int64)
            i += 1
        }
    }
    output = q as integer
}

export function benchmark_div64_unsigned(b: &testing::B) {
    let mutable q = 1 as uint64
    {
        let mutable i = 1
        while i <= b.n {
            q = ((0x7fffffffffffffff as uint64) - (i as uint64) - (q & 1)) / (i as uint64)
            i += 1
        }
    }
    output = q as integer
}

export function benchmark_div64(b: &testing::B) {
    let mutable q = 1 as int64
    {
        let mutable i = 1
        while i <= b.n {
            q = ((0x7fffffffffffffff as int64) - (i as int64) - (q & 1)) / (i as int64)
            i += 1
        }
    }
    output = q as integer
}

export function benchmark_div64_neg_divisor(b: &testing::B) {
    let mutable q = (-1) as int64
    {
        let mutable i = 1
        while i <= b.n {
            q = ((0x7fffffffffffffff as int64) - (i as int64) - (q & 1)) / -(i as int64)
            i += 1
        }
    }
    output = q as integer
}

export function benchmark_div64_neg_dividend(b: &testing::B) {
    let mutable q = (-1) as int64
    {
        let mutable i = 1
        while i <= b.n {
            q = -((0x7fffffffffffffff as int64) - (i as int64) - (q & 1)) / (i as int64)
            i += 1
        }
    }
    output = q as integer
}

export function benchmark_div64_neg_both(b: &testing::B) {
    let mutable q = (-1) as int64
    {
        let mutable i = 1
        while i <= b.n {
            q = -((0x7fffffffffffffff as int64) - (i as int64) - (q & 1)) / -(i as int64)
            i += 1
        }
    }
    output = q as integer
}

export function benchmark_mod64_unsigned_small(b: &testing::B) {
    let mutable r = 1 as uint64
    {
        let mutable i = 1
        while i <= b.n {
            r = ((i as uint64) + r) % (i as uint64)
            i += 1
        }
    }
    output = r as integer
}

export function benchmark_mod64_small(b: &testing::B) {
    let mutable r = 1 as int64
    {
        let mutable i = 1
        while i <= b.n {
            r = ((i as int64) + r) % (i as int64)
            i += 1
        }
    }
    output = r as integer
}

export function benchmark_mod64_small_neg_divisor(b: &testing::B) {
    let mutable r = (-1) as int64
    {
        let mutable i = 1
        while i <= b.n {
            r = ((i as int64) - r) % -(i as int64)
            i += 1
        }
    }
    output = r as integer
}

export function benchmark_mod64_small_neg_dividend(b: &testing::B) {
    let mutable r = (-1) as int64
    {
        let mutable i = 1
        while i <= b.n {
            r = -((i as int64) - r) % (i as int64)
            i += 1
        }
    }
    output = r as integer
}

export function benchmark_mod64_small_neg_both(b: &testing::B) {
    let mutable r = 1 as int64
    {
        let mutable i = 1
        while i <= b.n {
            r = -((i as int64) + r) % -(i as int64)
            i += 1
        }
    }
    output = r as integer
}

export function benchmark_mod64_unsigned(b: &testing::B) {
    let mutable r = 1 as uint64
    {
        let mutable i = 1
        while i <= b.n {
            r = ((0x7fffffffffffffff as uint64) - (i as uint64) - (r & 1)) % (i as uint64)
            i += 1
        }
    }
    output = r as integer
}

export function benchmark_mod64(b: &testing::B) {
    let mutable r = 1 as int64
    {
        let mutable i = 1
        while i <= b.n {
            r = ((0x7fffffffffffffff as int64) - (i as int64) - (r & 1)) % (i as int64)
            i += 1
        }
    }
    output = r as integer
}

export function benchmark_mod64_neg_divisor(b: &testing::B) {
    let mutable r = (-1) as int64
    {
        let mutable i = 1
        while i <= b.n {
            r = ((0x7fffffffffffffff as int64) - (i as int64) - (r & 1)) % -(i as int64)
            i += 1
        }
    }
    output = r as integer
}

export function benchmark_mod64_neg_dividend(b: &testing::B) {
    let mutable r = (-1) as int64
    {
        let mutable i = 1
        while i <= b.n {
            r = -((0x7fffffffffffffff as int64) - (i as int64) - (r & 1)) % (i as int64)
            i += 1
        }
    }
    output = r as integer
}

export function benchmark_mod64_neg_both(b: &testing::B) {
    let mutable r = 1 as int64
    {
        let mutable i = 1
        while i <= b.n {
            r = -((0x7fffffffffffffff as int64) - (i as int64) - (r & 1)) % -(i as int64)
            i += 1
        }
    }
    output = r as integer
}

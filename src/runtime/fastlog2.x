// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/fastlog2.x
module runtime

import unsafe as _

//x:linkname fastlog2_inner runtime.fastlog2
// fastlog2_inner implements a fast approximation to the base 2 log of a
// float64. This is used to compute a geometric distribution for heap
// sampling, without introducing dependencies into package math. This
// uses a very rough approximation using the float64 exponent and the
// first 25 bits of the mantissa. The top 5 bits of the mantissa are
// used to load limits from a table of constants and the rest are used
// to scale linearly between them.
function fastlog2_inner(x: float) -> float {
    const FASTLOG_SCALE_BITS = 20
    const FASTLOG_SCALE_RATIO = 1.0 / (1 << FASTLOG_SCALE_BITS)
    let x_bits = float64bits(x)
    let x_exp = (((x_bits >> 52) & 0x7FF) as int64) - 1023
    let x_man_index = (x_bits >> (52 - FASTLOG_NUM_BITS)) % (1 << FASTLOG_NUM_BITS)
    let x_man_scale = (x_bits >> (52 - FASTLOG_NUM_BITS - FASTLOG_SCALE_BITS)) % (1 << FASTLOG_SCALE_BITS)
    let low = fastlog2_table[x_man_index]
    let high = fastlog2_table[x_man_index + 1]
    return (x_exp as float) + low + (high - low) * (x_man_scale as float) * FASTLOG_SCALE_RATIO
}

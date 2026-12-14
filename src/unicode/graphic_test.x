// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/unicode/graphic_test.go
module unicode_test

import testing
import unicode as .

export function test_is_control_latin1(mutable t: &testing::T) {
    {
        let mutable i = 0 as character
        while i <= MAX_LATIN1 {
            let got = is_control(i)
            let mutable want = false
            when {
                0x00 <= i and i <= 0x1F => {
                    want = true
                }
                0x7F <= i and i <= 0x9F => {
                    want = true
                }
            }
            if got != want {
                t.common.errorf("%U incorrect: got %t; want %t", i, got, want)
            }
            i += 1
        }
    }
}

export function test_is_letter_latin1(mutable t: &testing::T) {
    {
        let mutable i = 0 as character
        while i <= MAX_LATIN1 {
            let got = is_letter(i)
            let want = is(letter, i)
            if got != want {
                t.common.errorf("%U incorrect: got %t; want %t", i, got, want)
            }
            i += 1
        }
    }
}

export function test_is_upper_latin1(mutable t: &testing::T) {
    {
        let mutable i = 0 as character
        while i <= MAX_LATIN1 {
            let got = is_upper(i)
            let want = is(upper, i)
            if got != want {
                t.common.errorf("%U incorrect: got %t; want %t", i, got, want)
            }
            i += 1
        }
    }
}

export function test_is_lower_latin1(mutable t: &testing::T) {
    {
        let mutable i = 0 as character
        while i <= MAX_LATIN1 {
            let got = is_lower(i)
            let want = is(lower, i)
            if got != want {
                t.common.errorf("%U incorrect: got %t; want %t", i, got, want)
            }
            i += 1
        }
    }
}

export function test_number_latin1(mutable t: &testing::T) {
    {
        let mutable i = 0 as character
        while i <= MAX_LATIN1 {
            let got = is_number(i)
            let want = is(number, i)
            if got != want {
                t.common.errorf("%U incorrect: got %t; want %t", i, got, want)
            }
            i += 1
        }
    }
}

export function test_is_print_latin1(mutable t: &testing::T) {
    {
        let mutable i = 0 as character
        while i <= MAX_LATIN1 {
            let got = is_print(i)
            let mutable want = in(i, print_ranges...)
            if i == ' ' {
                want = true
            }
            if got != want {
                t.common.errorf("%U incorrect: got %t; want %t", i, got, want)
            }
            i += 1
        }
    }
}

export function test_is_graphic_latin1(mutable t: &testing::T) {
    {
        let mutable i = 0 as character
        while i <= MAX_LATIN1 {
            let got = is_graphic(i)
            let want = in(i, graphic_ranges...)
            if got != want {
                t.common.errorf("%U incorrect: got %t; want %t", i, got, want)
            }
            i += 1
        }
    }
}

export function test_is_punct_latin1(mutable t: &testing::T) {
    {
        let mutable i = 0 as character
        while i <= MAX_LATIN1 {
            let got = is_punct(i)
            let want = is(punct, i)
            if got != want {
                t.common.errorf("%U incorrect: got %t; want %t", i, got, want)
            }
            i += 1
        }
    }
}

export function test_is_space_latin1(mutable t: &testing::T) {
    {
        let mutable i = 0 as character
        while i <= MAX_LATIN1 {
            let got = is_space(i)
            let want = is(white_space, i)
            if got != want {
                t.common.errorf("%U incorrect: got %t; want %t", i, got, want)
            }
            i += 1
        }
    }
}

export function test_is_symbol_latin1(mutable t: &testing::T) {
    {
        let mutable i = 0 as character
        while i <= MAX_LATIN1 {
            let got = is_symbol(i)
            let want = is(symbol, i)
            if got != want {
                t.common.errorf("%U incorrect: got %t; want %t", i, got, want)
            }
            i += 1
        }
    }
}

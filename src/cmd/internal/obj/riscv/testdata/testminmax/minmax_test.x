// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build riscv64

module testminmax

import testing

extern function test_min1(mutable a: int64) -> int64

extern function test_min2(mutable a: int64, mutable b: int64) -> int64

extern function test_min3(mutable a: int64, mutable b: int64) -> int64

extern function test_min4(mutable a: int64, mutable b: int64) -> int64

extern function test_max1(mutable a: int64) -> int64

extern function test_max2(mutable a: int64, mutable b: int64) -> int64

extern function test_max3(mutable a: int64, mutable b: int64) -> int64

extern function test_max4(mutable a: int64, mutable b: int64) -> int64

extern function test_minu1(mutable a: int64) -> int64

extern function test_minu2(mutable a: int64, mutable b: int64) -> int64

extern function test_minu3(mutable a: int64, mutable b: int64) -> int64

extern function test_minu4(mutable a: int64, mutable b: int64) -> int64

extern function test_maxu1(mutable a: int64) -> int64

extern function test_maxu2(mutable a: int64, mutable b: int64) -> int64

extern function test_maxu3(mutable a: int64, mutable b: int64) -> int64

extern function test_maxu4(mutable a: int64, mutable b: int64) -> int64

export function test_min(mutable t: &testing::T) {
    let mutable tests = ([struct { a: int64, b: int64, want: int64 }]) { struct { a: int64, b: int64, want: int64 } { a: 1, b: 2, want: 1 }, struct { a: int64, b: int64, want: int64 } { a: 2, b: 1, want: 1 }, struct { a: int64, b: int64, want: int64 } { a: 2, b: 2, want: 2 }, struct { a: int64, b: int64, want: int64 } { a: 1, b: -1, want: -1 }, struct { a: int64, b: int64, want: int64 } { a: -1, b: 1, want: -1 } }
    for test in tests {
        {
            let mutable got = test_min1(test.a)
            if got != test.a {
                t.errorf("Assembly testMIN1 %v = %v, want %v", test.a, got, test.a)
            }
        }
        {
            let mutable got_1 = test_min2(test.a, test.b)
            if got_1 != test.want {
                t.errorf("Assembly testMIN2 %v, %v = %v, want %v", test.a, test.b, got_1, test.want)
            }
        }
        {
            let mutable got_2 = test_min3(test.a, test.b)
            if got_2 != test.want {
                t.errorf("Assembly testMIN3 %v, %v = %v, want %v", test.a, test.b, got_2, test.want)
            }
        }
        {
            let mutable got_3 = test_min4(test.a, test.b)
            if got_3 != test.want {
                t.errorf("Assembly testMIN4 %v, %v = %v, want %v", test.a, test.b, got_3, test.want)
            }
        }
    }
}

export function test_max(mutable t: &testing::T) {
    let mutable tests = ([struct { a: int64, b: int64, want: int64 }]) { struct { a: int64, b: int64, want: int64 } { a: 1, b: 2, want: 2 }, struct { a: int64, b: int64, want: int64 } { a: 2, b: 1, want: 2 }, struct { a: int64, b: int64, want: int64 } { a: 2, b: 2, want: 2 }, struct { a: int64, b: int64, want: int64 } { a: 1, b: -1, want: 1 }, struct { a: int64, b: int64, want: int64 } { a: -1, b: 1, want: 1 } }
    for test in tests {
        {
            let mutable got = test_max1(test.a)
            if got != test.a {
                t.errorf("Assembly testMAX1 %v = %v, want %v", test.a, got, test.a)
            }
        }
        {
            let mutable got_1 = test_max2(test.a, test.b)
            if got_1 != test.want {
                t.errorf("Assembly testMAX2 %v, %v = %v, want %v", test.a, test.b, got_1, test.want)
            }
        }
        {
            let mutable got_2 = test_max3(test.a, test.b)
            if got_2 != test.want {
                t.errorf("Assembly testMAX3 %v, %v = %v, want %v", test.a, test.b, got_2, test.want)
            }
        }
        {
            let mutable got_3 = test_max4(test.a, test.b)
            if got_3 != test.want {
                t.errorf("Assembly testMAX4 %v, %v = %v, want %v", test.a, test.b, got_3, test.want)
            }
        }
    }
}

export function test_minu(mutable t: &testing::T) {
    let mutable tests = ([struct { a: int64, b: int64, want: int64 }]) { struct { a: int64, b: int64, want: int64 } { a: 1, b: 2, want: 1 }, struct { a: int64, b: int64, want: int64 } { a: 2, b: 1, want: 1 }, struct { a: int64, b: int64, want: int64 } { a: 2, b: 2, want: 2 }, struct { a: int64, b: int64, want: int64 } { a: 1, b: -1, want: 1 }, struct { a: int64, b: int64, want: int64 } { a: -1, b: 1, want: 1 } }
    for test in tests {
        {
            let mutable got = test_minu1(test.a)
            if got != test.a {
                t.errorf("Assembly testMINU1 %v = %v, want %v", test.a, got, test.a)
            }
        }
        {
            let mutable got_1 = test_minu2(test.a, test.b)
            if got_1 != test.want {
                t.errorf("Assembly testMINU2 %v, %v = %v, want %v", test.a, test.b, got_1, test.want)
            }
        }
        {
            let mutable got_2 = test_minu3(test.a, test.b)
            if got_2 != test.want {
                t.errorf("Assembly testMINU3 %v, %v = %v, want %v", test.a, test.b, got_2, test.want)
            }
        }
        {
            let mutable got_3 = test_minu4(test.a, test.b)
            if got_3 != test.want {
                t.errorf("Assembly testMINU4 %v, %v = %v, want %v", test.a, test.b, got_3, test.want)
            }
        }
    }
}

export function test_maxu(mutable t: &testing::T) {
    let mutable tests = ([struct { a: int64, b: int64, want: int64 }]) { struct { a: int64, b: int64, want: int64 } { a: 1, b: 2, want: 2 }, struct { a: int64, b: int64, want: int64 } { a: 2, b: 1, want: 2 }, struct { a: int64, b: int64, want: int64 } { a: 2, b: 2, want: 2 }, struct { a: int64, b: int64, want: int64 } { a: 1, b: -1, want: -1 }, struct { a: int64, b: int64, want: int64 } { a: -1, b: 1, want: -1 } }
    for test in tests {
        {
            let mutable got = test_maxu1(test.a)
            if got != test.a {
                t.errorf("Assembly testMAXU1 %v = %v, want %v", test.a, got, test.a)
            }
        }
        {
            let mutable got_1 = test_maxu2(test.a, test.b)
            if got_1 != test.want {
                t.errorf("Assembly testMAXU2 %v, %v = %v, want %v", test.a, test.b, got_1, test.want)
            }
        }
        {
            let mutable got_2 = test_maxu3(test.a, test.b)
            if got_2 != test.want {
                t.errorf("Assembly testMAXU3 %v, %v = %v, want %v", test.a, test.b, got_2, test.want)
            }
        }
        {
            let mutable got_3 = test_maxu4(test.a, test.b)
            if got_3 != test.want {
                t.errorf("Assembly testMAXU4 %v, %v = %v, want %v", test.a, test.b, got_3, test.want)
            }
        }
    }
}

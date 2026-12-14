// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/logic_test.go
module test

import testing

export function test_logic64(mutable t: &testing::T) {
    let values = ([int64; 11]) { -1 << 63, (1 << 63) - 1, -4, -3, -2, -1, 0, 1, 2, 3, 4 }
    let zero = function(x: int64) -> int64 {
        return 0
    }
    let id = function(x: int64) -> int64 {
        return x
    }
    let or_else = function(x: int64, y: int64) -> int64 {
        return x | y
    }
    let and_also = function(x: int64, y: int64) -> int64 {
        return x & y
    }
    let y = function(x: int64, y: int64) -> int64 {
        return y
    }
    for test in ([struct { name: string, f: (int64) -> int64, golden: (int64) -> int64 }; 13]) { struct { name: string, f: (int64) -> int64, golden: (int64) -> int64 } { name: "x|x", f: function(x: int64) -> int64 {
        return x | x
    }, golden: id }, struct { name: string, f: (int64) -> int64, golden: (int64) -> int64 } { name: "x|0", f: function(x: int64) -> int64 {
        return x | 0
    }, golden: id }, struct { name: string, f: (int64) -> int64, golden: (int64) -> int64 } { name: "x|-1", f: function(x: int64) -> int64 {
        return x | -1
    }, golden: function(x: int64) -> int64 {
        return -1
    } }, struct { name: string, f: (int64) -> int64, golden: (int64) -> int64 } { name: "x&x", f: function(x: int64) -> int64 {
        return x & x
    }, golden: id }, struct { name: string, f: (int64) -> int64, golden: (int64) -> int64 } { name: "x&0", f: function(x: int64) -> int64 {
        return x & 0
    }, golden: zero }, struct { name: string, f: (int64) -> int64, golden: (int64) -> int64 } { name: "x&-1", f: function(x: int64) -> int64 {
        return x & -1
    }, golden: id }, struct { name: string, f: (int64) -> int64, golden: (int64) -> int64 } { name: "x^x", f: function(x: int64) -> int64 {
        return x ^ x
    }, golden: zero }, struct { name: string, f: (int64) -> int64, golden: (int64) -> int64 } { name: "x^0", f: function(x: int64) -> int64 {
        return x ^ 0
    }, golden: id }, struct { name: string, f: (int64) -> int64, golden: (int64) -> int64 } { name: "x^-1", f: function(x: int64) -> int64 {
        return x ^ -1
    }, golden: function(x: int64) -> int64 {
        return ~x
    } }, struct { name: string, f: (int64) -> int64, golden: (int64) -> int64 } { name: "x+0", f: function(x: int64) -> int64 {
        return x + 0
    }, golden: id }, struct { name: string, f: (int64) -> int64, golden: (int64) -> int64 } { name: "x-x", f: function(x: int64) -> int64 {
        return x - x
    }, golden: zero }, struct { name: string, f: (int64) -> int64, golden: (int64) -> int64 } { name: "x*0", f: function(x: int64) -> int64 {
        return x * 0
    }, golden: zero }, struct { name: string, f: (int64) -> int64, golden: (int64) -> int64 } { name: "^^x", f: function(x: int64) -> int64 {
        return ~(~x)
    }, golden: id } } {
        for v in values {
            let got = test.f(v)
            let want = test.golden(v)
            if want != got {
                t.errorf("[%s](%d)=%d, want %d", test.name, v, got, want)
            }
        }
    }
    for test in ([struct { name: string, f: (int64, int64) -> int64, golden: (int64, int64) -> int64 }; 15]) { struct { name: string, f: (int64, int64) -> int64, golden: (int64, int64) -> int64 } { name: "x|(x|y)", f: function(x: int64, y: int64) -> int64 {
        return x | (x | y)
    }, golden: or_else }, struct { name: string, f: (int64, int64) -> int64, golden: (int64, int64) -> int64 } { name: "x|(y|x)", f: function(x: int64, y: int64) -> int64 {
        return x | (y | x)
    }, golden: or_else }, struct { name: string, f: (int64, int64) -> int64, golden: (int64, int64) -> int64 } { name: "(x|y)|x", f: function(x: int64, y: int64) -> int64 {
        return x | y | x
    }, golden: or_else }, struct { name: string, f: (int64, int64) -> int64, golden: (int64, int64) -> int64 } { name: "(y|x)|x", f: function(x: int64, y: int64) -> int64 {
        return y | x | x
    }, golden: or_else }, struct { name: string, f: (int64, int64) -> int64, golden: (int64, int64) -> int64 } { name: "x&(x&y)", f: function(x: int64, y: int64) -> int64 {
        return x & (x & y)
    }, golden: and_also }, struct { name: string, f: (int64, int64) -> int64, golden: (int64, int64) -> int64 } { name: "x&(y&x)", f: function(x: int64, y: int64) -> int64 {
        return x & (y & x)
    }, golden: and_also }, struct { name: string, f: (int64, int64) -> int64, golden: (int64, int64) -> int64 } { name: "(x&y)&x", f: function(x: int64, y: int64) -> int64 {
        return x & y & x
    }, golden: and_also }, struct { name: string, f: (int64, int64) -> int64, golden: (int64, int64) -> int64 } { name: "(y&x)&x", f: function(x: int64, y: int64) -> int64 {
        return y & x & x
    }, golden: and_also }, struct { name: string, f: (int64, int64) -> int64, golden: (int64, int64) -> int64 } { name: "x^(x^y)", f: function(x: int64, y: int64) -> int64 {
        return x ^ (x ^ y)
    }, golden: y }, struct { name: string, f: (int64, int64) -> int64, golden: (int64, int64) -> int64 } { name: "x^(y^x)", f: function(x: int64, y: int64) -> int64 {
        return x ^ (y ^ x)
    }, golden: y }, struct { name: string, f: (int64, int64) -> int64, golden: (int64, int64) -> int64 } { name: "(x^y)^x", f: function(x: int64, y: int64) -> int64 {
        return x ^ y ^ x
    }, golden: y }, struct { name: string, f: (int64, int64) -> int64, golden: (int64, int64) -> int64 } { name: "(y^x)^x", f: function(x: int64, y: int64) -> int64 {
        return y ^ x ^ x
    }, golden: y }, struct { name: string, f: (int64, int64) -> int64, golden: (int64, int64) -> int64 } { name: "-(y-x)", f: function(x: int64, y: int64) -> int64 {
        return -(y - x)
    }, golden: function(x: int64, y: int64) -> int64 {
        return x - y
    } }, struct { name: string, f: (int64, int64) -> int64, golden: (int64, int64) -> int64 } { name: "(x+y)-x", f: function(x: int64, y: int64) -> int64 {
        return x + y - x
    }, golden: y }, struct { name: string, f: (int64, int64) -> int64, golden: (int64, int64) -> int64 } { name: "(y+x)-x", f: function(x: int64, y: int64) -> int64 {
        return y + x - x
    }, golden: y } } {
        for v in values {
            for w in values {
                let got = test.f(v, w)
                let want = test.golden(v, w)
                if want != got {
                    t.errorf("[%s](%d,%d)=%d, want %d", test.name, v, w, got, want)
                }
            }
        }
    }
}

export function test_logic32(mutable t: &testing::T) {
    let values = ([int32; 11]) { -1 << 31, (1 << 31) - 1, -4, -3, -2, -1, 0, 1, 2, 3, 4 }
    let zero = function(x: int32) -> int32 {
        return 0
    }
    let id = function(x: int32) -> int32 {
        return x
    }
    let or_else = function(x: int32, y: int32) -> int32 {
        return x | y
    }
    let and_also = function(x: int32, y: int32) -> int32 {
        return x & y
    }
    let y = function(x: int32, y: int32) -> int32 {
        return y
    }
    for test in ([struct { name: string, f: (int32) -> int32, golden: (int32) -> int32 }; 13]) { struct { name: string, f: (int32) -> int32, golden: (int32) -> int32 } { name: "x|x", f: function(x: int32) -> int32 {
        return x | x
    }, golden: id }, struct { name: string, f: (int32) -> int32, golden: (int32) -> int32 } { name: "x|0", f: function(x: int32) -> int32 {
        return x | 0
    }, golden: id }, struct { name: string, f: (int32) -> int32, golden: (int32) -> int32 } { name: "x|-1", f: function(x: int32) -> int32 {
        return x | -1
    }, golden: function(x: int32) -> int32 {
        return -1
    } }, struct { name: string, f: (int32) -> int32, golden: (int32) -> int32 } { name: "x&x", f: function(x: int32) -> int32 {
        return x & x
    }, golden: id }, struct { name: string, f: (int32) -> int32, golden: (int32) -> int32 } { name: "x&0", f: function(x: int32) -> int32 {
        return x & 0
    }, golden: zero }, struct { name: string, f: (int32) -> int32, golden: (int32) -> int32 } { name: "x&-1", f: function(x: int32) -> int32 {
        return x & -1
    }, golden: id }, struct { name: string, f: (int32) -> int32, golden: (int32) -> int32 } { name: "x^x", f: function(x: int32) -> int32 {
        return x ^ x
    }, golden: zero }, struct { name: string, f: (int32) -> int32, golden: (int32) -> int32 } { name: "x^0", f: function(x: int32) -> int32 {
        return x ^ 0
    }, golden: id }, struct { name: string, f: (int32) -> int32, golden: (int32) -> int32 } { name: "x^-1", f: function(x: int32) -> int32 {
        return x ^ -1
    }, golden: function(x: int32) -> int32 {
        return ~x
    } }, struct { name: string, f: (int32) -> int32, golden: (int32) -> int32 } { name: "x+0", f: function(x: int32) -> int32 {
        return x + 0
    }, golden: id }, struct { name: string, f: (int32) -> int32, golden: (int32) -> int32 } { name: "x-x", f: function(x: int32) -> int32 {
        return x - x
    }, golden: zero }, struct { name: string, f: (int32) -> int32, golden: (int32) -> int32 } { name: "x*0", f: function(x: int32) -> int32 {
        return x * 0
    }, golden: zero }, struct { name: string, f: (int32) -> int32, golden: (int32) -> int32 } { name: "^^x", f: function(x: int32) -> int32 {
        return ~(~x)
    }, golden: id } } {
        for v in values {
            let got = test.f(v)
            let want = test.golden(v)
            if want != got {
                t.errorf("[%s](%d)=%d, want %d", test.name, v, got, want)
            }
        }
    }
    for test in ([struct { name: string, f: (int32, int32) -> int32, golden: (int32, int32) -> int32 }; 15]) { struct { name: string, f: (int32, int32) -> int32, golden: (int32, int32) -> int32 } { name: "x|(x|y)", f: function(x: int32, y: int32) -> int32 {
        return x | (x | y)
    }, golden: or_else }, struct { name: string, f: (int32, int32) -> int32, golden: (int32, int32) -> int32 } { name: "x|(y|x)", f: function(x: int32, y: int32) -> int32 {
        return x | (y | x)
    }, golden: or_else }, struct { name: string, f: (int32, int32) -> int32, golden: (int32, int32) -> int32 } { name: "(x|y)|x", f: function(x: int32, y: int32) -> int32 {
        return x | y | x
    }, golden: or_else }, struct { name: string, f: (int32, int32) -> int32, golden: (int32, int32) -> int32 } { name: "(y|x)|x", f: function(x: int32, y: int32) -> int32 {
        return y | x | x
    }, golden: or_else }, struct { name: string, f: (int32, int32) -> int32, golden: (int32, int32) -> int32 } { name: "x&(x&y)", f: function(x: int32, y: int32) -> int32 {
        return x & (x & y)
    }, golden: and_also }, struct { name: string, f: (int32, int32) -> int32, golden: (int32, int32) -> int32 } { name: "x&(y&x)", f: function(x: int32, y: int32) -> int32 {
        return x & (y & x)
    }, golden: and_also }, struct { name: string, f: (int32, int32) -> int32, golden: (int32, int32) -> int32 } { name: "(x&y)&x", f: function(x: int32, y: int32) -> int32 {
        return x & y & x
    }, golden: and_also }, struct { name: string, f: (int32, int32) -> int32, golden: (int32, int32) -> int32 } { name: "(y&x)&x", f: function(x: int32, y: int32) -> int32 {
        return y & x & x
    }, golden: and_also }, struct { name: string, f: (int32, int32) -> int32, golden: (int32, int32) -> int32 } { name: "x^(x^y)", f: function(x: int32, y: int32) -> int32 {
        return x ^ (x ^ y)
    }, golden: y }, struct { name: string, f: (int32, int32) -> int32, golden: (int32, int32) -> int32 } { name: "x^(y^x)", f: function(x: int32, y: int32) -> int32 {
        return x ^ (y ^ x)
    }, golden: y }, struct { name: string, f: (int32, int32) -> int32, golden: (int32, int32) -> int32 } { name: "(x^y)^x", f: function(x: int32, y: int32) -> int32 {
        return x ^ y ^ x
    }, golden: y }, struct { name: string, f: (int32, int32) -> int32, golden: (int32, int32) -> int32 } { name: "(y^x)^x", f: function(x: int32, y: int32) -> int32 {
        return y ^ x ^ x
    }, golden: y }, struct { name: string, f: (int32, int32) -> int32, golden: (int32, int32) -> int32 } { name: "-(y-x)", f: function(x: int32, y: int32) -> int32 {
        return -(y - x)
    }, golden: function(x: int32, y: int32) -> int32 {
        return x - y
    } }, struct { name: string, f: (int32, int32) -> int32, golden: (int32, int32) -> int32 } { name: "(x+y)-x", f: function(x: int32, y: int32) -> int32 {
        return x + y - x
    }, golden: y }, struct { name: string, f: (int32, int32) -> int32, golden: (int32, int32) -> int32 } { name: "(y+x)-x", f: function(x: int32, y: int32) -> int32 {
        return y + x - x
    }, golden: y } } {
        for v in values {
            for w in values {
                let got = test.f(v, w)
                let want = test.golden(v, w)
                if want != got {
                    t.errorf("[%s](%d,%d)=%d, want %d", test.name, v, w, got, want)
                }
            }
        }
    }
}

export function test_logic16(mutable t: &testing::T) {
    let values = ([int16; 11]) { -1 << 15, (1 << 15) - 1, -4, -3, -2, -1, 0, 1, 2, 3, 4 }
    let zero = function(x: int16) -> int16 {
        return 0
    }
    let id = function(x: int16) -> int16 {
        return x
    }
    let or_else = function(x: int16, y: int16) -> int16 {
        return x | y
    }
    let and_also = function(x: int16, y: int16) -> int16 {
        return x & y
    }
    let y = function(x: int16, y: int16) -> int16 {
        return y
    }
    for test in ([struct { name: string, f: (int16) -> int16, golden: (int16) -> int16 }; 13]) { struct { name: string, f: (int16) -> int16, golden: (int16) -> int16 } { name: "x|x", f: function(x: int16) -> int16 {
        return x | x
    }, golden: id }, struct { name: string, f: (int16) -> int16, golden: (int16) -> int16 } { name: "x|0", f: function(x: int16) -> int16 {
        return x | 0
    }, golden: id }, struct { name: string, f: (int16) -> int16, golden: (int16) -> int16 } { name: "x|-1", f: function(x: int16) -> int16 {
        return x | -1
    }, golden: function(x: int16) -> int16 {
        return -1
    } }, struct { name: string, f: (int16) -> int16, golden: (int16) -> int16 } { name: "x&x", f: function(x: int16) -> int16 {
        return x & x
    }, golden: id }, struct { name: string, f: (int16) -> int16, golden: (int16) -> int16 } { name: "x&0", f: function(x: int16) -> int16 {
        return x & 0
    }, golden: zero }, struct { name: string, f: (int16) -> int16, golden: (int16) -> int16 } { name: "x&-1", f: function(x: int16) -> int16 {
        return x & -1
    }, golden: id }, struct { name: string, f: (int16) -> int16, golden: (int16) -> int16 } { name: "x^x", f: function(x: int16) -> int16 {
        return x ^ x
    }, golden: zero }, struct { name: string, f: (int16) -> int16, golden: (int16) -> int16 } { name: "x^0", f: function(x: int16) -> int16 {
        return x ^ 0
    }, golden: id }, struct { name: string, f: (int16) -> int16, golden: (int16) -> int16 } { name: "x^-1", f: function(x: int16) -> int16 {
        return x ^ -1
    }, golden: function(x: int16) -> int16 {
        return ~x
    } }, struct { name: string, f: (int16) -> int16, golden: (int16) -> int16 } { name: "x+0", f: function(x: int16) -> int16 {
        return x + 0
    }, golden: id }, struct { name: string, f: (int16) -> int16, golden: (int16) -> int16 } { name: "x-x", f: function(x: int16) -> int16 {
        return x - x
    }, golden: zero }, struct { name: string, f: (int16) -> int16, golden: (int16) -> int16 } { name: "x*0", f: function(x: int16) -> int16 {
        return x * 0
    }, golden: zero }, struct { name: string, f: (int16) -> int16, golden: (int16) -> int16 } { name: "^^x", f: function(x: int16) -> int16 {
        return ~(~x)
    }, golden: id } } {
        for v in values {
            let got = test.f(v)
            let want = test.golden(v)
            if want != got {
                t.errorf("[%s](%d)=%d, want %d", test.name, v, got, want)
            }
        }
    }
    for test in ([struct { name: string, f: (int16, int16) -> int16, golden: (int16, int16) -> int16 }; 15]) { struct { name: string, f: (int16, int16) -> int16, golden: (int16, int16) -> int16 } { name: "x|(x|y)", f: function(x: int16, y: int16) -> int16 {
        return x | (x | y)
    }, golden: or_else }, struct { name: string, f: (int16, int16) -> int16, golden: (int16, int16) -> int16 } { name: "x|(y|x)", f: function(x: int16, y: int16) -> int16 {
        return x | (y | x)
    }, golden: or_else }, struct { name: string, f: (int16, int16) -> int16, golden: (int16, int16) -> int16 } { name: "(x|y)|x", f: function(x: int16, y: int16) -> int16 {
        return x | y | x
    }, golden: or_else }, struct { name: string, f: (int16, int16) -> int16, golden: (int16, int16) -> int16 } { name: "(y|x)|x", f: function(x: int16, y: int16) -> int16 {
        return y | x | x
    }, golden: or_else }, struct { name: string, f: (int16, int16) -> int16, golden: (int16, int16) -> int16 } { name: "x&(x&y)", f: function(x: int16, y: int16) -> int16 {
        return x & (x & y)
    }, golden: and_also }, struct { name: string, f: (int16, int16) -> int16, golden: (int16, int16) -> int16 } { name: "x&(y&x)", f: function(x: int16, y: int16) -> int16 {
        return x & (y & x)
    }, golden: and_also }, struct { name: string, f: (int16, int16) -> int16, golden: (int16, int16) -> int16 } { name: "(x&y)&x", f: function(x: int16, y: int16) -> int16 {
        return x & y & x
    }, golden: and_also }, struct { name: string, f: (int16, int16) -> int16, golden: (int16, int16) -> int16 } { name: "(y&x)&x", f: function(x: int16, y: int16) -> int16 {
        return y & x & x
    }, golden: and_also }, struct { name: string, f: (int16, int16) -> int16, golden: (int16, int16) -> int16 } { name: "x^(x^y)", f: function(x: int16, y: int16) -> int16 {
        return x ^ (x ^ y)
    }, golden: y }, struct { name: string, f: (int16, int16) -> int16, golden: (int16, int16) -> int16 } { name: "x^(y^x)", f: function(x: int16, y: int16) -> int16 {
        return x ^ (y ^ x)
    }, golden: y }, struct { name: string, f: (int16, int16) -> int16, golden: (int16, int16) -> int16 } { name: "(x^y)^x", f: function(x: int16, y: int16) -> int16 {
        return x ^ y ^ x
    }, golden: y }, struct { name: string, f: (int16, int16) -> int16, golden: (int16, int16) -> int16 } { name: "(y^x)^x", f: function(x: int16, y: int16) -> int16 {
        return y ^ x ^ x
    }, golden: y }, struct { name: string, f: (int16, int16) -> int16, golden: (int16, int16) -> int16 } { name: "-(y-x)", f: function(x: int16, y: int16) -> int16 {
        return -(y - x)
    }, golden: function(x: int16, y: int16) -> int16 {
        return x - y
    } }, struct { name: string, f: (int16, int16) -> int16, golden: (int16, int16) -> int16 } { name: "(x+y)-x", f: function(x: int16, y: int16) -> int16 {
        return x + y - x
    }, golden: y }, struct { name: string, f: (int16, int16) -> int16, golden: (int16, int16) -> int16 } { name: "(y+x)-x", f: function(x: int16, y: int16) -> int16 {
        return y + x - x
    }, golden: y } } {
        for v in values {
            for w in values {
                let got = test.f(v, w)
                let want = test.golden(v, w)
                if want != got {
                    t.errorf("[%s](%d,%d)=%d, want %d", test.name, v, w, got, want)
                }
            }
        }
    }
}

export function test_logic8(mutable t: &testing::T) {
    let values = ([int8; 11]) { -1 << 7, (1 << 7) - 1, -4, -3, -2, -1, 0, 1, 2, 3, 4 }
    let zero = function(x: int8) -> int8 {
        return 0
    }
    let id = function(x: int8) -> int8 {
        return x
    }
    let or_else = function(x: int8, y: int8) -> int8 {
        return x | y
    }
    let and_also = function(x: int8, y: int8) -> int8 {
        return x & y
    }
    let y = function(x: int8, y: int8) -> int8 {
        return y
    }
    for test in ([struct { name: string, f: (int8) -> int8, golden: (int8) -> int8 }; 13]) { struct { name: string, f: (int8) -> int8, golden: (int8) -> int8 } { name: "x|x", f: function(x: int8) -> int8 {
        return x | x
    }, golden: id }, struct { name: string, f: (int8) -> int8, golden: (int8) -> int8 } { name: "x|0", f: function(x: int8) -> int8 {
        return x | 0
    }, golden: id }, struct { name: string, f: (int8) -> int8, golden: (int8) -> int8 } { name: "x|-1", f: function(x: int8) -> int8 {
        return x | -1
    }, golden: function(x: int8) -> int8 {
        return -1
    } }, struct { name: string, f: (int8) -> int8, golden: (int8) -> int8 } { name: "x&x", f: function(x: int8) -> int8 {
        return x & x
    }, golden: id }, struct { name: string, f: (int8) -> int8, golden: (int8) -> int8 } { name: "x&0", f: function(x: int8) -> int8 {
        return x & 0
    }, golden: zero }, struct { name: string, f: (int8) -> int8, golden: (int8) -> int8 } { name: "x&-1", f: function(x: int8) -> int8 {
        return x & -1
    }, golden: id }, struct { name: string, f: (int8) -> int8, golden: (int8) -> int8 } { name: "x^x", f: function(x: int8) -> int8 {
        return x ^ x
    }, golden: zero }, struct { name: string, f: (int8) -> int8, golden: (int8) -> int8 } { name: "x^0", f: function(x: int8) -> int8 {
        return x ^ 0
    }, golden: id }, struct { name: string, f: (int8) -> int8, golden: (int8) -> int8 } { name: "x^-1", f: function(x: int8) -> int8 {
        return x ^ -1
    }, golden: function(x: int8) -> int8 {
        return ~x
    } }, struct { name: string, f: (int8) -> int8, golden: (int8) -> int8 } { name: "x+0", f: function(x: int8) -> int8 {
        return x + 0
    }, golden: id }, struct { name: string, f: (int8) -> int8, golden: (int8) -> int8 } { name: "x-x", f: function(x: int8) -> int8 {
        return x - x
    }, golden: zero }, struct { name: string, f: (int8) -> int8, golden: (int8) -> int8 } { name: "x*0", f: function(x: int8) -> int8 {
        return x * 0
    }, golden: zero }, struct { name: string, f: (int8) -> int8, golden: (int8) -> int8 } { name: "^^x", f: function(x: int8) -> int8 {
        return ~(~x)
    }, golden: id } } {
        for v in values {
            let got = test.f(v)
            let want = test.golden(v)
            if want != got {
                t.errorf("[%s](%d)=%d, want %d", test.name, v, got, want)
            }
        }
    }
    for test in ([struct { name: string, f: (int8, int8) -> int8, golden: (int8, int8) -> int8 }; 15]) { struct { name: string, f: (int8, int8) -> int8, golden: (int8, int8) -> int8 } { name: "x|(x|y)", f: function(x: int8, y: int8) -> int8 {
        return x | (x | y)
    }, golden: or_else }, struct { name: string, f: (int8, int8) -> int8, golden: (int8, int8) -> int8 } { name: "x|(y|x)", f: function(x: int8, y: int8) -> int8 {
        return x | (y | x)
    }, golden: or_else }, struct { name: string, f: (int8, int8) -> int8, golden: (int8, int8) -> int8 } { name: "(x|y)|x", f: function(x: int8, y: int8) -> int8 {
        return x | y | x
    }, golden: or_else }, struct { name: string, f: (int8, int8) -> int8, golden: (int8, int8) -> int8 } { name: "(y|x)|x", f: function(x: int8, y: int8) -> int8 {
        return y | x | x
    }, golden: or_else }, struct { name: string, f: (int8, int8) -> int8, golden: (int8, int8) -> int8 } { name: "x&(x&y)", f: function(x: int8, y: int8) -> int8 {
        return x & (x & y)
    }, golden: and_also }, struct { name: string, f: (int8, int8) -> int8, golden: (int8, int8) -> int8 } { name: "x&(y&x)", f: function(x: int8, y: int8) -> int8 {
        return x & (y & x)
    }, golden: and_also }, struct { name: string, f: (int8, int8) -> int8, golden: (int8, int8) -> int8 } { name: "(x&y)&x", f: function(x: int8, y: int8) -> int8 {
        return x & y & x
    }, golden: and_also }, struct { name: string, f: (int8, int8) -> int8, golden: (int8, int8) -> int8 } { name: "(y&x)&x", f: function(x: int8, y: int8) -> int8 {
        return y & x & x
    }, golden: and_also }, struct { name: string, f: (int8, int8) -> int8, golden: (int8, int8) -> int8 } { name: "x^(x^y)", f: function(x: int8, y: int8) -> int8 {
        return x ^ (x ^ y)
    }, golden: y }, struct { name: string, f: (int8, int8) -> int8, golden: (int8, int8) -> int8 } { name: "x^(y^x)", f: function(x: int8, y: int8) -> int8 {
        return x ^ (y ^ x)
    }, golden: y }, struct { name: string, f: (int8, int8) -> int8, golden: (int8, int8) -> int8 } { name: "(x^y)^x", f: function(x: int8, y: int8) -> int8 {
        return x ^ y ^ x
    }, golden: y }, struct { name: string, f: (int8, int8) -> int8, golden: (int8, int8) -> int8 } { name: "(y^x)^x", f: function(x: int8, y: int8) -> int8 {
        return y ^ x ^ x
    }, golden: y }, struct { name: string, f: (int8, int8) -> int8, golden: (int8, int8) -> int8 } { name: "-(y-x)", f: function(x: int8, y: int8) -> int8 {
        return -(y - x)
    }, golden: function(x: int8, y: int8) -> int8 {
        return x - y
    } }, struct { name: string, f: (int8, int8) -> int8, golden: (int8, int8) -> int8 } { name: "(x+y)-x", f: function(x: int8, y: int8) -> int8 {
        return x + y - x
    }, golden: y }, struct { name: string, f: (int8, int8) -> int8, golden: (int8, int8) -> int8 } { name: "(y+x)-x", f: function(x: int8, y: int8) -> int8 {
        return y + x - x
    }, golden: y } } {
        for v in values {
            for w in values {
                let got = test.f(v, w)
                let want = test.golden(v, w)
                if want != got {
                    t.errorf("[%s](%d,%d)=%d, want %d", test.name, v, w, got, want)
                }
            }
        }
    }
}

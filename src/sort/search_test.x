// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/sort/search_test.x
module sort_test

import math.bits
import runtime
import sort as .
import strings as stringspkg
import testing

function f(a: [integer], x: integer) -> (integer) -> boolean {
    return function(i: integer) -> boolean {
        return a[i] >= x
    }
}

let data = [-10, -5, 0, 1, 2, 3, 5, 7, 11, 100, 100, 100, 1000, 10000]

let tests: [struct { name: string, n: integer, f: (integer) -> boolean, i: integer }] = [struct { name: string, n: integer, f: (integer) -> boolean, i: integer } { name: "empty", n: 0, f: nil, i: 0 }, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "1 1",
    n: 1,
    f: function(i: integer) -> boolean {
        return i >= 1
    },
    i: 1,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "1 true",
    n: 1,
    f: function(i: integer) -> boolean {
        return true
    },
    i: 0,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "1 false",
    n: 1,
    f: function(i: integer) -> boolean {
        return false
    },
    i: 1,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "1e9 991",
    n: 1e9,
    f: function(i: integer) -> boolean {
        return i >= 991
    },
    i: 991,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "1e9 true",
    n: 1e9,
    f: function(i: integer) -> boolean {
        return true
    },
    i: 0,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "1e9 false",
    n: 1e9,
    f: function(i: integer) -> boolean {
        return false
    },
    i: 1e9,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "data -20",
    n: data.length(),
    f: f(data, -20),
    i: 0,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "data -10",
    n: data.length(),
    f: f(data, -10),
    i: 0,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "data -9",
    n: data.length(),
    f: f(data, -9),
    i: 1,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "data -6",
    n: data.length(),
    f: f(data, -6),
    i: 1,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "data -5",
    n: data.length(),
    f: f(data, -5),
    i: 1,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "data 3",
    n: data.length(),
    f: f(data, 3),
    i: 5,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "data 11",
    n: data.length(),
    f: f(data, 11),
    i: 8,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "data 99",
    n: data.length(),
    f: f(data, 99),
    i: 9,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "data 100",
    n: data.length(),
    f: f(data, 100),
    i: 9,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "data 101",
    n: data.length(),
    f: f(data, 101),
    i: 12,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "data 10000",
    n: data.length(),
    f: f(data, 10000),
    i: 13,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "data 10001",
    n: data.length(),
    f: f(data, 10001),
    i: 14,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "descending a",
    n: 7,
    f: function(i: integer) -> boolean {
        return ([integer]) { 99, 99, 59, 42, 7, 0, -1, -1 }[i] <= 7
    },
    i: 4,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "descending 7",
    n: 1e9,
    f: function(i: integer) -> boolean {
        return 1e9 - i <= 7
    },
    i: 1e9 - 7,
}, struct { name: string, n: integer, f: (integer) -> boolean, i: integer } {
    name: "overflow",
    n: 2e9,
    f: function(i: integer) -> boolean {
        return false
    },
    i: 2e9,
}]

export function test_search(mutable t: &testing::T) {
    for e in tests {
        let i = search(e.n, e.f)
        if i != e.i {
            t.errorf("%s: expected index %d; got %d", e.name, e.i, i)
        }
    }
}

export function test_find(mutable t: &testing::T) {
    let str1 = ["foo"]
    let str2 = ["ab", "ca"]
    let str3 = ["mo", "qo", "vo"]
    let str4 = ["ab", "ad", "ca", "xy"]
    let str_repeats = ["ba", "ca", "da", "da", "da", "ka", "ma", "ma", "ta"]
    let str_same = ["xx", "xx", "xx"]
    let tests: [struct { data: [string], target: string, want_pos: integer, want_found: boolean }] = [struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: ([string])::with_length(0),
        target: "foo",
        want_pos: 0,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: ([string])::with_length(0),
        target: "",
        want_pos: 0,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str1,
        target: "foo",
        want_pos: 0,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str1,
        target: "bar",
        want_pos: 0,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str1,
        target: "zx",
        want_pos: 1,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str2,
        target: "aa",
        want_pos: 0,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str2,
        target: "ab",
        want_pos: 0,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str2,
        target: "ad",
        want_pos: 1,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str2,
        target: "ca",
        want_pos: 1,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str2,
        target: "ra",
        want_pos: 2,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str3,
        target: "bb",
        want_pos: 0,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str3,
        target: "mo",
        want_pos: 0,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str3,
        target: "nb",
        want_pos: 1,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str3,
        target: "qo",
        want_pos: 1,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str3,
        target: "tr",
        want_pos: 2,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str3,
        target: "vo",
        want_pos: 2,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str3,
        target: "xr",
        want_pos: 3,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "aa",
        want_pos: 0,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "ab",
        want_pos: 0,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "ac",
        want_pos: 1,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "ad",
        want_pos: 1,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "ax",
        want_pos: 2,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "ca",
        want_pos: 2,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "cc",
        want_pos: 3,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "dd",
        want_pos: 3,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "xy",
        want_pos: 3,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "zz",
        want_pos: 4,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str_repeats,
        target: "da",
        want_pos: 2,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str_repeats,
        target: "db",
        want_pos: 5,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str_repeats,
        target: "ma",
        want_pos: 6,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str_repeats,
        target: "mb",
        want_pos: 8,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str_same,
        target: "xx",
        want_pos: 0,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str_same,
        target: "ab",
        want_pos: 0,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str_same,
        target: "zz",
        want_pos: 3,
        want_found: false,
    }]
    for tt in tests {
        t.run(tt.target, function(mutable t: &testing::T) {
            let cmp = function(i: integer) -> integer {
                return stringspkg::compare(tt.target, tt.data[i])
            }
            let (pos, found) = find(tt.data.length(), cmp)
            if pos != tt.want_pos or found != tt.want_found {
                t.errorf("Find got (%v, %v), want (%v, %v)", pos, found, tt.want_pos, tt.want_found)
            }
        })
    }
}

// log2 computes the binary logarithm of x, rounded up to the next integer.
// (log2(0) == 0, log2(1) == 0, log2(2) == 1, log2(3) == 2, etc.)
function log2(x: integer) -> integer {
    if x < 1 {
        return 0
    }
    return bits::len((x - 1) as uint)
}

export function test_search_efficiency(mutable t: &testing::T) {
    let mutable n = 100
    let mutable step = 1
    {
        let mutable exp = 2
        while exp < 10 {
            let max = log2(n)
            {
                let mutable x_iter_0 = 0
                while x_iter_0 < n {
                    let mutable x = x_iter_0
                    let mutable count = 0
                    let i = search(n, function(i: integer) -> boolean {
                        count += 1
                        return i >= x
                    })
                    if i != x {
                        t.errorf("n = %d: expected index %d; got %d", n, x, i)
                    }
                    if count > max {
                        t.errorf("n = %d, x = %d: expected <= %d calls; got %d", n, x, max, count)
                    }
                    x_iter_0 += step
                }
            }
            n *= 10
            step *= 10
            exp += 1
        }
    }
}

let fdata = ([float]) { -3.14, 0, 1, 2, 1000.7 }

let sdata = ["f", "foo", "foobar", "x"]

let wrappertests: [struct { name: string, result: integer, i: integer }] = [
    struct { name: string, result: integer, i: integer } { name: "SearchInts", result: search_ints(data, 11), i: 8 },
    struct { name: string, result: integer, i: integer } { name: "SearchFloat64s", result: search_float64s(fdata, 2.1), i: 4 },
    struct { name: string, result: integer, i: integer } { name: "SearchStrings", result: search_strings(sdata, ""), i: 0 },
    struct { name: string, result: integer, i: integer } { name: "IntSlice.Search", result: (data as IntSlice).search(0), i: 2 },
    struct { name: string, result: integer, i: integer } { name: "Float64Slice.Search", result: (fdata as Float64Slice).search(2.0), i: 3 },
    struct { name: string, result: integer, i: integer } { name: "StringSlice.Search", result: (sdata as StringSlice).search("x"), i: 3 }
]

export function test_search_wrappers(mutable t: &testing::T) {
    for e in wrappertests {
        if e.result != e.i {
            t.errorf("%s: expected index %d; got %d", e.name, e.i, e.result)
        }
    }
}

function run_search_wrappers() {
    search_ints(data, 11)
    search_float64s(fdata, 2.1)
    search_strings(sdata, "")
    (data as IntSlice).search(0)
    (fdata as Float64Slice).search(2.0)
    (sdata as StringSlice).search("x")
}

export function test_search_wrappers_dont_alloc(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping malloc count in short mode")
    }
    if runtime::gomaxprocs(0) > 1 {
        t.skip("skipping; GOMAXPROCS>1")
    }
    let allocs = testing::allocs_per_run(100, run_search_wrappers)
    if allocs != 0 {
        t.errorf("expected no allocs for runSearchWrappers, got %v", allocs)
    }
}

export function benchmark_search_wrappers(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            run_search_wrappers()
            i += 1
        }
    }
}

// Abstract exhaustive test: all sizes up to 100,
// all possible return values. If there are any small
// corner cases, this test exercises them.
export function test_search_exhaustive(mutable t: &testing::T) {
    {
        let mutable size = 0
        while size <= 100 {
            {
                let mutable targ_iter_1 = 0
                while targ_iter_1 <= size {
                    let mutable targ = targ_iter_1
                    let i = search(size, function(i: integer) -> boolean {
                        return i >= targ
                    })
                    if i != targ {
                        t.errorf("Search(%d, %d) = %d", size, targ, i)
                    }
                    targ_iter_1 += 1
                }
            }
            size += 1
        }
    }
}

// Abstract exhaustive test for Find.
export function test_find_exhaustive(mutable t: &testing::T) {
    {
        let mutable size = 0
        while size <= 100 {
            {
                let mutable x_iter_2 = 1
                while x_iter_2 <= size * 2 + 1 {
                    let mutable x = x_iter_2
                    let mutable want_found: boolean = false
                    let mutable want_pos: integer = 0
                    let cmp = function(i: integer) -> integer {
                        return x - (i + 1) * 2
                    }
                    let (pos, found) = find(size, cmp)
                    if x % 2 == 0 {
                        want_pos = x / 2 - 1
                        want_found = true
                    } else {
                        want_pos = x / 2
                        want_found = false
                    }
                    if found != want_found or pos != want_pos {
                        t.errorf("Find(%d, %d): got (%v, %v), want (%v, %v)", size, x, pos, found, want_pos, want_found)
                    }
                    x_iter_2 += 1
                }
            }
            size += 1
        }
    }
}

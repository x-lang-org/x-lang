module main

import testing

//x:noinline
function test_slice_len_cap12_ssa(mutable a_1: [integer; 10], mutable i: integer, mutable j: integer) -> (integer, integer) {
    let mutable b_1 = a_1[i..<j]
    return (b_1.length(), b_1.capacity())
}

//x:noinline
function test_slice_len_cap1_ssa(mutable a_1: [integer; 10], mutable i: integer, mutable j: integer) -> (integer, integer) {
    let mutable b_1 = a_1[i..]
    return (b_1.length(), b_1.capacity())
}

//x:noinline
function test_slice_len_cap2_ssa(mutable a_1: [integer; 10], mutable i: integer, mutable j: integer) -> (integer, integer) {
    let mutable b_1 = a_1[..<j]
    return (b_1.length(), b_1.capacity())
}

function test_slice_len_cap(mutable t: &testing::T) {
    let mutable a_1 = ([integer; 10]) { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 }
    let mutable tests_1 = ([struct { fn: (a: [integer; 10], i: integer, j: integer) -> (integer, integer), i: integer, j: integer, l: integer, c: integer }; 13]) { struct { fn: (a: [integer; 10], i: integer, j: integer) -> (integer, integer), i: integer, j: integer, l: integer, c: integer } { fn: test_slice_len_cap12_ssa, i: 0, j: 0, l: 0, c: 10 }, struct { fn: (a: [integer; 10], i: integer, j: integer) -> (integer, integer), i: integer, j: integer, l: integer, c: integer } { fn: test_slice_len_cap12_ssa, i: 0, j: 1, l: 1, c: 10 }, struct { fn: (a: [integer; 10], i: integer, j: integer) -> (integer, integer), i: integer, j: integer, l: integer, c: integer } { fn: test_slice_len_cap12_ssa, i: 0, j: 10, l: 10, c: 10 }, struct { fn: (a: [integer; 10], i: integer, j: integer) -> (integer, integer), i: integer, j: integer, l: integer, c: integer } { fn: test_slice_len_cap12_ssa, i: 10, j: 10, l: 0, c: 0 }, struct { fn: (a: [integer; 10], i: integer, j: integer) -> (integer, integer), i: integer, j: integer, l: integer, c: integer } { fn: test_slice_len_cap12_ssa, i: 0, j: 5, l: 5, c: 10 }, struct { fn: (a: [integer; 10], i: integer, j: integer) -> (integer, integer), i: integer, j: integer, l: integer, c: integer } { fn: test_slice_len_cap12_ssa, i: 5, j: 5, l: 0, c: 5 }, struct { fn: (a: [integer; 10], i: integer, j: integer) -> (integer, integer), i: integer, j: integer, l: integer, c: integer } { fn: test_slice_len_cap12_ssa, i: 5, j: 10, l: 5, c: 5 }, struct { fn: (a: [integer; 10], i: integer, j: integer) -> (integer, integer), i: integer, j: integer, l: integer, c: integer } { fn: test_slice_len_cap1_ssa, i: 0, j: -1, l: 0, c: 10 }, struct { fn: (a: [integer; 10], i: integer, j: integer) -> (integer, integer), i: integer, j: integer, l: integer, c: integer } { fn: test_slice_len_cap1_ssa, i: 5, j: -1, l: 5, c: 5 }, struct { fn: (a: [integer; 10], i: integer, j: integer) -> (integer, integer), i: integer, j: integer, l: integer, c: integer } { fn: test_slice_len_cap1_ssa, i: 10, j: -1, l: 0, c: 0 }, struct { fn: (a: [integer; 10], i: integer, j: integer) -> (integer, integer), i: integer, j: integer, l: integer, c: integer } { fn: test_slice_len_cap2_ssa, i: -1, j: 0, l: 0, c: 10 }, struct { fn: (a: [integer; 10], i: integer, j: integer) -> (integer, integer), i: integer, j: integer, l: integer, c: integer } { fn: test_slice_len_cap2_ssa, i: -1, j: 5, l: 5, c: 10 }, struct { fn: (a: [integer; 10], i: integer, j: integer) -> (integer, integer), i: integer, j: integer, l: integer, c: integer } { fn: test_slice_len_cap2_ssa, i: -1, j: 10, l: 10, c: 10 } }
    for (i, test_1) in tests_1 {
        {
            let (mutable l, mutable c) = test_1.fn(a_1, test_1.i, test_1.j)
            if (l != test_1.l) and (c != test_1.c) {
                t.errorf("#%d len(a[%d:%d]), cap(a[%d:%d]) = %d %d, want %d %d", i, test_1.i, test_1.j, test_1.i, test_1.j, l, c, test_1.l, test_1.c)
            }
        }
    }
}

//x:noinline
function test_slice_get_element_ssa(mutable a_1: [integer; 10], mutable i: integer, mutable j: integer, mutable p: integer) -> integer {
    return a_1[i..<j][p]
}

function test_slice_get_element(mutable t: &testing::T) {
    let mutable a_1 = ([integer; 10]) { 0, 10, 20, 30, 40, 50, 60, 70, 80, 90 }
    let mutable tests_1 = ([struct { i: integer, j: integer, p: integer, want: integer }; 4]) { struct { i: integer, j: integer, p: integer, want: integer } { i: 0, j: 10, p: 2, want: 20 }, struct { i: integer, j: integer, p: integer, want: integer } { i: 0, j: 5, p: 4, want: 40 }, struct { i: integer, j: integer, p: integer, want: integer } { i: 5, j: 10, p: 3, want: 80 }, struct { i: integer, j: integer, p: integer, want: integer } { i: 1, j: 9, p: 7, want: 80 } }
    for (i, test_1) in tests_1 {
        {
            let mutable got = test_slice_get_element_ssa(a_1, test_1.i, test_1.j, test_1.p)
            if got != test_1.want {
                t.errorf("#%d a[%d:%d][%d] = %d, wanted %d", i, test_1.i, test_1.j, test_1.p, got, test_1.want)
            }
        }
    }
}

//x:noinline
function test_slice_set_element_ssa(mutable a_1: &[integer; 10], mutable i: integer, mutable j: integer, mutable p: integer, mutable x: integer) {
    (*a_1)[i..<j][p] = x
}

function test_slice_set_element(mutable t: &testing::T) {
    let mutable a_1 = ([integer; 10]) { 0, 10, 20, 30, 40, 50, 60, 70, 80, 90 }
    let mutable tests_1 = ([struct { i: integer, j: integer, p: integer, want: integer }; 4]) { struct { i: integer, j: integer, p: integer, want: integer } { i: 0, j: 10, p: 2, want: 17 }, struct { i: integer, j: integer, p: integer, want: integer } { i: 0, j: 5, p: 4, want: 11 }, struct { i: integer, j: integer, p: integer, want: integer } { i: 5, j: 10, p: 3, want: 28 }, struct { i: integer, j: integer, p: integer, want: integer } { i: 1, j: 9, p: 7, want: 99 } }
    for (i, test_1) in tests_1 {
        test_slice_set_element_ssa(&a_1, test_1.i, test_1.j, test_1.p, test_1.want)
        {
            let mutable got = a_1[test_1.i + test_1.p]
            if got != test_1.want {
                t.errorf("#%d a[%d:%d][%d] = %d, wanted %d", i, test_1.i, test_1.j, test_1.p, got, test_1.want)
            }
        }
    }
}

function test_slice_panic1(mutable t: &testing::T) {
    defer function() {
        {
            let mutable r = recover()
            if r != nil {
            }
        }
    }()
    let mutable a_1 = ([integer; 10]) { 0, 10, 20, 30, 40, 50, 60, 70, 80, 90 }
    test_slice_len_cap12_ssa(a_1, 3, 12)
    t.errorf("expected to panic, but didn't")
}

function test_slice_panic2(mutable t: &testing::T) {
    defer function() {
        {
            let mutable r = recover()
            if r != nil {
            }
        }
    }()
    let mutable a_1 = ([integer; 10]) { 0, 10, 20, 30, 40, 50, 60, 70, 80, 90 }
    test_slice_get_element_ssa(a_1, 3, 7, 4)
    t.errorf("expected to panic, but didn't")
}

export function test_array(mutable t: &testing::T) {
    test_slice_len_cap(t)
    test_slice_get_element(t)
    test_slice_set_element(t)
    test_slice_panic1(t)
    test_slice_panic2(t)
}

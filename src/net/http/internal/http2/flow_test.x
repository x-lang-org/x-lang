// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/flow_test.go
module http2

import testing

export function test_in_flow_take(mutable t: &testing::T) {
    let mutable f = Inflow {}
    f.init(100)
    if not f.take(40) {
        t.common.fatalf("f.take(40) from 100: got false, want true")
    }
    if not f.take(40) {
        t.common.fatalf("f.take(40) from 60: got false, want true")
    }
    if f.take(40) {
        t.common.fatalf("f.take(40) from 20: got true, want false")
    }
    if not f.take(20) {
        t.common.fatalf("f.take(20) from 20: got false, want true")
    }
}

export function test_inflow_add_small(mutable t: &testing::T) {
    let mutable f = Inflow {}
    f.init(0)
    {
        let got = f.add(1)
        let want = 1 as int32
        if got != want {
            t.common.fatalf("f.add(1) to 1 = %v, want %v", got, want)
        }
    }
}

export function test_inflow_add(mutable t: &testing::T) {
    let mutable f = Inflow {}
    f.init(10 * INFLOW_MIN_REFRESH_inner)
    {
        let got = f.add(INFLOW_MIN_REFRESH_inner - 1)
        let want = 0 as int32
        if got != want {
            t.common.fatalf("f.add(minRefresh - 1) = %v, want %v", got, want)
        }
    }
    {
        let got = f.add(1)
        let want = INFLOW_MIN_REFRESH_inner as int32
        if got != want {
            t.common.fatalf("f.add(minRefresh) = %v, want %v", got, want)
        }
    }
}

export function test_take_inflows(mutable t: &testing::T) {
    let mutable a = Inflow {}
    let mutable b = Inflow {}
    a.init(10)
    b.init(20)
    if not take_inflows(&a, &b, 5) {
        t.common.fatalf("takeInflows(a, b, 5) from 10, 20: got false, want true")
    }
    if take_inflows(&a, &b, 6) {
        t.common.fatalf("takeInflows(a, b, 6) from 5, 15: got true, want false")
    }
    if not take_inflows(&a, &b, 5) {
        t.common.fatalf("takeInflows(a, b, 5) from 5, 15: got false, want true")
    }
}

export function test_out_flow(mutable t: &testing::T) {
    let mutable st = Outflow {}
    let mutable conn = ConnOutflow {}
    st.conn = &conn
    st.add(3)
    conn.add(2)
    {
        let (got, ok) = st.available()
        if not ok or got != 2 {
            t.common.errorf("available = %d, %v; want 2, true", got, ok)
        }
    }
    st.take(2)
    {
        let got = conn.n
        let want = 0 as int32
        if got != want {
            t.common.errorf("after taking 2, conn = %d; want %d", got, want)
        }
    }
    {
        let (got, ok) = st.available()
        if not ok or got != 0 {
            t.common.errorf("after taking 2, stream = %d, %v; want 0, true", got, ok)
        }
    }
}

export function test_out_flow_add(mutable t: &testing::T) {
    let mutable f = Outflow {}
    f.conn = &ConnOutflow {}
    f.conn.add((1 << 31) - 1)
    if not f.add(1) {
        t.common.fatal("failed to add 1")
    }
    if not f.add(-1) {
        t.common.fatal("failed to add -1")
    }
    {
        let (got, ok) = f.available()
        if not ok or got != 0 {
            t.common.fatalf("size = %d, %v; want 0, true", got, ok)
        }
    }
    if not f.add((1 << 31) - 1) {
        t.common.fatal("failed to add 2^31-1")
    }
    {
        let (got, ok) = f.available()
        if not ok or got != (1 << 31) - 1 {
            t.common.fatalf("size = %d, %v; want %d, true", got, ok, (1 << 31) - 1)
        }
    }
    if f.add(1) {
        t.common.fatal("adding 1 to max shouldn't be allowed")
    }
}

export function test_out_flow_add_overflow(mutable t: &testing::T) {
    let mutable f = Outflow {}
    f.conn = &ConnOutflow {}
    f.conn.add((1 << 31) - 1)
    if not f.add(0) {
        t.common.fatal("failed to add 0")
    }
    if not f.add(-1) {
        t.common.fatal("failed to add -1")
    }
    if not f.add(0) {
        t.common.fatal("failed to add 0")
    }
    if not f.add(1) {
        t.common.fatal("failed to add 1")
    }
    if not f.add(1) {
        t.common.fatal("failed to add 1")
    }
    if not f.add(0) {
        t.common.fatal("failed to add 0")
    }
    if not f.add(-3) {
        t.common.fatal("failed to add -3")
    }
    {
        let (got, ok) = f.available()
        if not ok or got != -2 {
            t.common.fatalf("size = %d, %v; want -2, true", got, ok)
        }
    }
    if not f.add((1 << 31) - 1) {
        t.common.fatal("failed to add 2^31-1")
    }
    {
        let (got, ok) = f.available()
        if not ok or got != 1 + -3 + (1 << 31) - 1 {
            t.common.fatalf("size = %d, %v; want %d, true", got, ok, 1 + -3 + (1 << 31) - 1)
        }
    }
}

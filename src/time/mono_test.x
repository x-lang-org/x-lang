// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/time/mono_test.go
module time_test

import strings
import testing
import time as .
import unsafe as _

//go:linkname test_has_monotonic_clock time.TestHasMonotonicClock
export function test_has_monotonic_clock(mutable t: &testing::T) {
    let yes = function(expr: string, mutable tt: Time) {
        if get_mono(&tt) == 0 {
            t.errorf("%s: missing monotonic clock reading", expr)
        }
    }
    let no = function(expr: string, mutable tt: Time) {
        if get_mono(&tt) != 0 {
            t.errorf("%s: unexpected monotonic clock reading", expr)
        }
    }
    yes("<-After(1)", after(1).receive())
    let mutable ticker = new_ticker(1)
    yes("<-Tick(1)", ticker.c.receive())
    ticker.stop()
    no("Date(2009, 11, 23, 0, 0, 0, 0, UTC)", date(2009, 11, 23, 0, 0, 0, 0, utc))
    let (tp, _) = parse(UNIX_DATE, "Sat Mar  7 11:06:39 PST 2015")
    no("Parse(UnixDate, \"Sat Mar  7 11:06:39 PST 2015\")", tp)
    no("Unix(1486057371, 0)", unix(1486057371, 0))
    yes("Now()", now())
    let tu = unix(1486057371, 0)
    let mutable tm = tu
    set_mono(&tm, 123456)
    no("tu", tu)
    yes("tm", tm)
    no("tu.Add(1)", tu.add(1))
    no("tu.In(UTC)", tu.in(utc))
    no("tu.AddDate(1, 1, 1)", tu.add_date(1, 1, 1))
    no("tu.AddDate(0, 0, 0)", tu.add_date(0, 0, 0))
    no("tu.Local()", tu.local())
    no("tu.UTC()", tu.utc())
    no("tu.Round(2)", tu.round(2))
    no("tu.Truncate(2)", tu.truncate(2))
    yes("tm.Add(1)", tm.add(1))
    no("tm.AddDate(1, 1, 1)", tm.add_date(1, 1, 1))
    no("tm.AddDate(0, 0, 0)", tm.add_date(0, 0, 0))
    no("tm.In(UTC)", tm.in(utc))
    no("tm.Local()", tm.local())
    no("tm.UTC()", tm.utc())
    no("tm.Round(2)", tm.round(2))
    no("tm.Truncate(2)", tm.truncate(2))
}

//go:linkname test_monotonic_add time.TestMonotonicAdd
export function test_monotonic_add(mutable t: &testing::T) {
    let mutable tm = unix(1486057371, 123456)
    set_mono(&tm, 123456789012345)
    let mutable t2 = tm.add(1e8)
    if t2.nanosecond() != 100123456 {
        t.errorf("t2.Nanosecond() = %d, want 100123456", t2.nanosecond())
    }
    if get_mono(&t2) != 123456889012345 {
        t.errorf("t2.mono = %d, want 123456889012345", get_mono(&t2))
    }
    let mutable t3 = tm.add(-9e18)
    if t3.nanosecond() != 123456 {
        t.errorf("t3.Nanosecond() = %d, want 123456", t3.nanosecond())
    }
    if get_mono(&t3) != 0 {
        t.errorf("t3.mono = %d, want 0 (wall time out of range for monotonic reading)", get_mono(&t3))
    }
    let mutable t4 = tm.add(+9e18)
    if t4.nanosecond() != 123456 {
        t.errorf("t4.Nanosecond() = %d, want 123456", t4.nanosecond())
    }
    if get_mono(&t4) != 0 {
        t.errorf("t4.mono = %d, want 0 (wall time out of range for monotonic reading)", get_mono(&t4))
    }
    let tn = now()
    let tn1 = tn.add(1 * HOUR)
    sleep(100 * MILLISECOND)
    let d = until(tn1)
    if d < 59 * MINUTE {
        t.errorf("Until(Now().Add(1*Hour)) = %v, wanted at least 59m", d)
    }
    let now = now()
    if now.after(tn1) {
        t.errorf("Now().After(Now().Add(1*Hour)) = true, want false")
    }
    if not tn1.after(now) {
        t.errorf("Now().Add(1*Hour).After(now) = false, want true")
    }
    if tn1.before(now) {
        t.errorf("Now().Add(1*Hour).Before(Now()) = true, want false")
    }
    if not now.before(tn1) {
        t.errorf("Now().Before(Now().Add(1*Hour)) = false, want true")
    }
    {
        let got = now.compare(tn1)
        let want = -1
        if got != want {
            t.errorf("Now().Compare(Now().Add(1*Hour)) = %d, want %d", got, want)
        }
    }
    {
        let got = tn1.compare(now)
        let want = 1
        if got != want {
            t.errorf("Now().Add(1*Hour).Compare(Now()) = %d, want %d", got, want)
        }
    }
}

//go:linkname test_monotonic_sub time.TestMonotonicSub
export function test_monotonic_sub(mutable t: &testing::T) {
    let mutable t1 = unix(1483228799, 995e6)
    set_mono(&t1, 123456789012345)
    let mutable t2 = unix(1483228799, 5e6)
    set_mono(&t2, 123456789012345 + 10e6)
    let mutable t3 = unix(1483228799, 995e6)
    set_mono(&t3, 123456789012345 + 1e9)
    let mutable t1w = t1.add_date(0, 0, 0)
    if get_mono(&t1w) != 0 {
        t.fatalf("AddDate didn't strip monotonic clock reading")
    }
    let mutable t2w = t2.add_date(0, 0, 0)
    if get_mono(&t2w) != 0 {
        t.fatalf("AddDate didn't strip monotonic clock reading")
    }
    let mutable t3w = t3.add_date(0, 0, 0)
    if get_mono(&t3w) != 0 {
        t.fatalf("AddDate didn't strip monotonic clock reading")
    }
    let sub = function(txs: string, tys: string, tx: Time, txw: Time, ty: Time, tyw: Time, d: Duration, dw: Duration) {
        let check = function(expr: string, d: Duration, want: Duration) {
            if d != want {
                t.errorf("%s = %v, want %v", expr, d, want)
            }
        }
        check(txs + ".Sub(" + tys + ")", tx.sub(ty), d)
        check(txs + "w.Sub(" + tys + ")", txw.sub(ty), dw)
        check(txs + ".Sub(" + tys + "w)", tx.sub(tyw), dw)
        check(txs + "w.Sub(" + tys + "w)", txw.sub(tyw), dw)
    }
    sub("t1", "t1", t1, t1w, t1, t1w, 0, 0)
    sub("t1", "t2", t1, t1w, t2, t2w, -10 * MILLISECOND, 990 * MILLISECOND)
    sub("t1", "t3", t1, t1w, t3, t3w, -1000 * MILLISECOND, 0)
    sub("t2", "t1", t2, t2w, t1, t1w, 10 * MILLISECOND, -990 * MILLISECOND)
    sub("t2", "t2", t2, t2w, t2, t2w, 0, 0)
    sub("t2", "t3", t2, t2w, t3, t3w, -990 * MILLISECOND, -990 * MILLISECOND)
    sub("t3", "t1", t3, t3w, t1, t1w, 1000 * MILLISECOND, 0)
    sub("t3", "t2", t3, t3w, t2, t2w, 990 * MILLISECOND, 990 * MILLISECOND)
    sub("t3", "t3", t3, t3w, t3, t3w, 0, 0)
    let cmp = function(txs: string, tys: string, tx: Time, txw: Time, ty: Time, tyw: Time, c: integer, cw: integer) {
        let check = function(expr: string, b: any, want: any) {
            if b != want {
                t.errorf("%s = %v, want %v", expr, b, want)
            }
        }
        check(txs + ".After(" + tys + ")", tx.after(ty), c > 0)
        check(txs + "w.After(" + tys + ")", txw.after(ty), cw > 0)
        check(txs + ".After(" + tys + "w)", tx.after(tyw), cw > 0)
        check(txs + "w.After(" + tys + "w)", txw.after(tyw), cw > 0)
        check(txs + ".Before(" + tys + ")", tx.before(ty), c < 0)
        check(txs + "w.Before(" + tys + ")", txw.before(ty), cw < 0)
        check(txs + ".Before(" + tys + "w)", tx.before(tyw), cw < 0)
        check(txs + "w.Before(" + tys + "w)", txw.before(tyw), cw < 0)
        check(txs + ".Equal(" + tys + ")", tx.equal(ty), c == 0)
        check(txs + "w.Equal(" + tys + ")", txw.equal(ty), cw == 0)
        check(txs + ".Equal(" + tys + "w)", tx.equal(tyw), cw == 0)
        check(txs + "w.Equal(" + tys + "w)", txw.equal(tyw), cw == 0)
        check(txs + ".Compare(" + tys + ")", tx.compare(ty), c)
        check(txs + "w.Compare(" + tys + ")", txw.compare(ty), cw)
        check(txs + ".Compare(" + tys + "w)", tx.compare(tyw), cw)
        check(txs + "w.Compare(" + tys + "w)", txw.compare(tyw), cw)
    }
    cmp("t1", "t1", t1, t1w, t1, t1w, 0, 0)
    cmp("t1", "t2", t1, t1w, t2, t2w, -1, +1)
    cmp("t1", "t3", t1, t1w, t3, t3w, -1, 0)
    cmp("t2", "t1", t2, t2w, t1, t1w, +1, -1)
    cmp("t2", "t2", t2, t2w, t2, t2w, 0, 0)
    cmp("t2", "t3", t2, t2w, t3, t3w, -1, -1)
    cmp("t3", "t1", t3, t3w, t1, t1w, +1, 0)
    cmp("t3", "t2", t3, t3w, t2, t2w, +1, +1)
    cmp("t3", "t3", t3, t3w, t3, t3w, 0, 0)
}

//go:linkname test_monotonic_overflow time.TestMonotonicOverflow
export function test_monotonic_overflow(mutable t: &testing::T) {
    let mutable t1 = now().add(-30 * SECOND)
    let mutable d = until(t1)
    if d < -35 * SECOND or -30 * SECOND < d {
        t.errorf("Until(Now().Add(-30s)) = %v, want roughly -30s (-35s to -30s)", d)
    }
    t1 = now().add(30 * SECOND)
    d = until(t1)
    if d < 25 * SECOND or 30 * SECOND < d {
        t.errorf("Until(Now().Add(-30s)) = %v, want roughly 30s (25s to 30s)", d)
    }
    let mutable t0 = now()
    t1 = t0.add(((1 << 63) - 1) as Duration)
    if get_mono(&t1) != 0 {
        t.errorf("Now().Add(maxDuration) has monotonic clock reading (%v => %v %d %d)", t0.string(), t1.string(), t0.unix(), t1.unix())
    }
    let mutable t2 = t1.add(-(((1 << 63) - 1) as Duration))
    d = since(t2)
    if d < -10 * SECOND or 10 * SECOND < d {
        t.errorf("Since(Now().Add(max).Add(-max)) = %v, want [-10s, 10s]", d)
    }
    t0 = now()
    t1 = t0.add(1 * HOUR)
    sleep(100 * MILLISECOND)
    t2 = now().add(-5 * SECOND)
    if not t1.after(t2) {
        t.errorf("Now().Add(1*Hour).After(Now().Add(-5*Second)) = false, want true\nt1=%v\nt2=%v", t1, t2)
    }
    if t2.after(t1) {
        t.errorf("Now().Add(-5*Second).After(Now().Add(1*Hour)) = true, want false\nt1=%v\nt2=%v", t1, t2)
    }
    if t1.before(t2) {
        t.errorf("Now().Add(1*Hour).Before(Now().Add(-5*Second)) = true, want false\nt1=%v\nt2=%v", t1, t2)
    }
    if not t2.before(t1) {
        t.errorf("Now().Add(-5*Second).Before(Now().Add(1*Hour)) = false, want true\nt1=%v\nt2=%v", t1, t2)
    }
    {
        let got = t1.compare(t2)
        let want = 1
        if got != want {
            t.errorf("Now().Add(1*Hour).Compare(Now().Add(-5*Second)) = %d, want %d\nt1=%v\nt2=%v", got, want, t1, t2)
        }
    }
    {
        let got = t2.compare(t1)
        let want = -1
        if got != want {
            t.errorf("Now().Add(-5*Second).Before(Now().Add(1*Hour)) = %d, want %d\nt1=%v\nt2=%v", got, want, t1, t2)
        }
    }
}

//go:linkname monotonic_string_tests time.monotonicStringTests
let monotonic_string_tests: [struct { mono: int64, want: string }] = [
    struct { mono: int64, want: string } { mono: 0, want: "m=+0.000000000" },
    struct { mono: int64, want: string } { mono: 123456789, want: "m=+0.123456789" },
    struct { mono: int64, want: string } { mono: -123456789, want: "m=-0.123456789" },
    struct { mono: int64, want: string } { mono: 123456789000, want: "m=+123.456789000" },
    struct { mono: int64, want: string } { mono: -123456789000, want: "m=-123.456789000" },
    struct { mono: int64, want: string } { mono: 9e18, want: "m=+9000000000.000000000" },
    struct { mono: int64, want: string } { mono: -9e18, want: "m=-9000000000.000000000" },
    struct { mono: int64, want: string } { mono: -1 << 63, want: "m=-9223372036.854775808" }
]

//go:linkname test_monotonic_string time.TestMonotonicString
export function test_monotonic_string(mutable t: &testing::T) {
    let t1 = now()
    t.logf("Now() = %v", t1)
    for tt in monotonic_string_tests {
        let mutable t1 = now()
        set_mono(&t1, tt.mono)
        let s = t1.string()
        let got = s[strings::last_index(s, " ") + 1..]
        if got != tt.want {
            t.errorf("with mono=%d: got %q; want %q", tt.mono, got, tt.want)
        }
    }
}

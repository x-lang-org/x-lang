// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/uuid/uuid_test.go
module uuid_test

import encoding.binary
import testing
import testing.synctest
import time
import uuid

export function test_new(mutable t: &testing::T) {
    for test in [struct { name: string, newf: () -> uuid::UUID, version: byte, variant: byte } {
        name: "New",
        newf: uuid::new,
        version: 4,
        variant: 0b10,
    }, struct { name: string, newf: () -> uuid::UUID, version: byte, variant: byte } {
        name: "NewV4",
        newf: uuid::new_v4,
        version: 4,
        variant: 0b10,
    }, struct { name: string, newf: () -> uuid::UUID, version: byte, variant: byte } {
        name: "NewV7",
        newf: uuid::new_v7,
        version: 7,
        variant: 0b10,
    }] {
        let u = test.newf()
        {
            let got = version(u)
            let want = test.version
            if got != want {
                t.common.errorf("%v: got version %v, want %v", test.name, got, want)
            }
        }
        {
            let got = variant(u)
            let want = test.variant
            if got != want {
                t.common.errorf("%v: got variant %v, want %v", test.name, got, want)
            }
        }
    }
}

function version(u: uuid::UUID) -> byte {
    return u[6] >> 4
}

function variant(u: uuid::UUID) -> byte {
    return u[8] >> 6
}

export function test_new_v7_millis(t: &testing::T) {
    let check = function(mutable t: &testing::T) {
        t.common.helper()
        let u = uuid::new_v7()
        let got = binary::big_endian.uint64(u[..<8]) >> 16
        let want = time::now().unix_milli() as uint64
        if got != want {
            t.common.errorf("at %v, NewV7() = %v; millis = %x, want %x", time::now(), u, got, want)
        }
    }
    synctest::test(t, function(t: &testing::T) {
        check(t)
        time::sleep(1 * time::HOUR)
        check(t)
        time::sleep(time::SECOND - 1 * time::NANOSECOND)
        check(t)
        time::sleep(2 * time::NANOSECOND)
        check(t)
    })
    synctest::test(t, function(t: &testing::T) {
        check(t)
    })
}

export function test_new_v7_collision(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let mutable last = uuid::new_v7()
        for _ in 0..<3 {
            for _ in 0..<(1 << 12) * 3 {
                let u = uuid::new_v7()
                if u.compare(last) != 1 {
                    t.common.fatalf("NewV7 returned UUIDs out of order:\nprevious: %v\n current: %v", last, u)
                }
                last = u
            }
            time::sleep(1 * time::MILLISECOND)
        }
    })
}

export function test_encode(mutable t: &testing::T) {
    let u: uuid::UUID = [0xf8, 0x1d, 0x4f, 0xae, 0x7d, 0xec, 0x11, 0xd0, 0xa7, 0x65, 0x00, 0xa0, 0xc9, 0x1e, 0x6b, 0xf6]
    let want = "f81d4fae-7dec-11d0-a765-00a0c91e6bf6"
    {
        let got = u.string()
        if got != want {
            t.common.errorf("u.String() = %q, want %q", got, want)
        }
    }
    {
        let (got, err) = u.marshal_text()
        if got as string != want or err != nil {
            t.common.errorf("u.MarshalText() = %q, %v; want %q, nil", got, err, want)
        }
    }
    let prefix = "urn:uuid:" as [byte]
    {
        let (got, err) = u.append_text(prefix)
        if got as string != (prefix as string) + want or err != nil {
            t.common.errorf("u.MarshalAppend(%q) = %q, %v; want %q, nil", prefix, got, err, (prefix as string) + want)
        }
    }
}

export function test_unmarshal_text(mutable t: &testing::T) {
    let mutable got: uuid::UUID = uuid::UUID::zero()
    let err = got.unmarshal_text("f81d4fae-7dec-11d0-a765-00a0c91e6bf6" as [byte])
    if err != nil {
        t.common.errorf("UnmarshalText: %v", err)
    }
    let want: uuid::UUID = [0xf8, 0x1d, 0x4f, 0xae, 0x7d, 0xec, 0x11, 0xd0, 0xa7, 0x65, 0x00, 0xa0, 0xc9, 0x1e, 0x6b, 0xf6]
    if got != want {
        t.common.errorf("got %q, want %q", got, want)
    }
}

export function test_parse_success(mutable t: &testing::T) {
    let u1: uuid::UUID = [0xf8, 0x1d, 0x4f, 0xae, 0x7d, 0xec, 0x11, 0xd0, 0xa7, 0x65, 0x00, 0xa0, 0xc9, 0x1e, 0x6b, 0xf6]
    for test in [
        struct { s: string, u: uuid::UUID } { s: "00000000-0000-0000-0000-000000000000", u: uuid::nil_val() },
        struct { s: string, u: uuid::UUID } { s: "ffffffff-ffff-ffff-ffff-ffffffffffff", u: uuid::max() },
        struct { s: string, u: uuid::UUID } { s: "f81d4fae-7dec-11d0-a765-00a0c91e6bf6", u: u1 },
        struct { s: string, u: uuid::UUID } { s: "F81D4FAE-7DEC-11D0-A765-00A0C91E6BF6", u: u1 },
        struct { s: string, u: uuid::UUID } { s: "f81d4fae7dec11d0a76500a0c91e6bf6", u: u1 },
        struct { s: string, u: uuid::UUID } { s: "{f81d4fae-7dec-11d0-a765-00a0c91e6bf6}", u: u1 },
        struct { s: string, u: uuid::UUID } { s: "urn:uuid:f81d4fae-7dec-11d0-a765-00a0c91e6bf6", u: u1 }
    ] {
        let (u, err) = uuid::parse(test.s)
        if err != nil {
            t.common.errorf("Parse(%q) = _, %v; want success", test.s, err)
        } else if u != test.u {
            t.common.errorf("Parse(%q) = %v, nil; want %v", test.s, u, test.u)
        }
    }
}

export function test_parse_errors(mutable t: &testing::T) {
    for test in [
        "", "0000000000000-0000-0000-000000000000", "00000000-000000000-0000-000000000000",
        "00000000-0000-000000000-000000000000", "00000000-0000-0000-00000000000000000",
        "00000000-0000-0000-0000-00000000000", "x0000000-0000-0000-0000-000000000000",
        "00000000-x000-0000-0000-000000000000", "00000000-0000-x000-0000-000000000000",
        "00000000-0000-0000-x000-000000000000", "00000000-0000-0000-0000-x00000000000",
        "{x0000000-0000-0000-0000-000000000000}", "urn:uuid:x000000-0000-0000-0000-000000000000",
        "x0000000000000000000000000000000", "0000-0000-0000-0000-0000-0000-0000-0000",
        "{00000000000000000000000000000000}", "{urn:uuid:00000000-0000-0000-0000-000000000000}",
        "urn:uuid:00000000000000000000000000000000"
    ] {
        let (got, err) = uuid::parse(test)
        if err == nil {
            t.common.errorf("Parse(%q) = %v, nil; want error", test, got)
        }
    }
}

export function test_compare(mutable t: &testing::T) {
    let uuids: [uuid::UUID] = [uuid::nil_val(), uuid::must_parse("f81d4fae-7dec-11d0-a765-00a0c91e6bf6"), uuid::max()]
    for (i, u) in uuids {
        {
            let got = u.compare(u)
            let want = 0
            if got != want {
                t.common.errorf("%v.Compare(itself) = %v, want %v", u, got, want)
            }
        }
        if i == 0 {
            continue
        }
        let prev = uuids[i - 1]
        {
            let got = u.compare(prev)
            let want = 1
            if got != want {
                t.common.errorf("%v.Compare(%v) = %v, want %v", u, prev, got, want)
            }
        }
        {
            let got = prev.compare(u)
            let want = -1
            if got != want {
                t.common.errorf("%v.Compare(%v) = %v, want %v", prev, u, got, want)
            }
        }
    }
}

export function benchmark_new_v4(mutable b: &testing::B) {
    while b.loop() {
        uuid::new_v4()
    }
}

export function benchmark_new_v7(mutable b: &testing::B) {
    while b.loop() {
        uuid::new_v7()
    }
}

export function benchmark_string(mutable b: &testing::B) {
    let u = uuid::must_parse("f81d4fae-7dec-11d0-a765-00a0c91e6bf6")
    while b.loop() {
        _ = u.string()
    }
}

export function benchmark_parse_success(mutable b: &testing::B) {
    while b.loop() {
        uuid::parse("f81d4fae-7dec-11d0-a765-00a0c91e6bf6")
    }
}

export function benchmark_parse_error(mutable b: &testing::B) {
    while b.loop() {
        uuid::parse("00000000-0000-0000-0000-00000000000X")
    }
}

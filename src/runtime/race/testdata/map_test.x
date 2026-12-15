// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import testing

export function test_race_map_rw(mutable t: &testing::T) {
    let mutable m = ({integer: integer})::new()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            _ = m[1]
            ch.send(true)
        }() }
    m[1] = 1
    ch.receive()
}

export function test_race_map_rw2(mutable t: &testing::T) {
    let mutable m = ({integer: integer})::new()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            (_, _) = m[1]
            ch.send(true)
        }() }
    m[1] = 1
    ch.receive()
}

export function test_race_map_rw_array(mutable t: &testing::T) {
    let mutable m = ({integer: [integer; 2]})::new()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            _ = m[1][1]
            ch.send(true)
        }() }
    m[2] = ([integer; 2]) { 1, 2 }
    ch.receive()
}

export function test_no_race_map_rr(mutable t: &testing::T) {
    let mutable m = ({integer: integer})::new()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            (_, _) = m[1]
            ch.send(true)
        }() }
    _ = m[1]
    ch.receive()
}

export function test_race_map_range(mutable t: &testing::T) {
    let mutable m = ({integer: integer})::new()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            for _ in m.keys() {
            }
            ch.send(true)
        }() }
    m[1] = 1
    ch.receive()
}

export function test_race_map_range2(mutable t: &testing::T) {
    let mutable m = ({integer: integer})::new()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            for _ in m.keys() {
            }
            ch.send(true)
        }() }
    m[1] = 1
    ch.receive()
}

export function test_no_race_map_range_range(mutable t: &testing::T) {
    let mutable m = ({integer: integer})::new()
    m[0] = 0
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            for _ in m.keys() {
            }
            ch.send(true)
        }() }
    for _ in m.keys() {
    }
    ch.receive()
}

export function test_race_map_len(mutable t: &testing::T) {
    let mutable m = ({string: boolean})::new()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            _ = m.length()
            ch.send(true)
        }() }
    m[""] = true
    ch.receive()
}

export function test_race_map_delete(mutable t: &testing::T) {
    let mutable m = ({string: boolean})::new()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            m.remove("")
            ch.send(true)
        }() }
    m[""] = true
    ch.receive()
}

export function test_race_map_len_delete(mutable t: &testing::T) {
    let mutable m = ({string: boolean})::new()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            m.remove("a")
            ch.send(true)
        }() }
    _ = m.length()
    ch.receive()
}

export function test_race_map_variable(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable m = ({integer: integer})::new()
    _ = m
    concurrently { function() {
            m = ({integer: integer})::new()
            ch.send(true)
        }() }
    m = ({integer: integer})::new()
    ch.receive()
}

export function test_race_map_variable2(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable m = ({integer: integer})::new()
    concurrently { function() {
            m[1] = 1
            ch.send(true)
        }() }
    m = ({integer: integer})::new()
    ch.receive()
}

export function test_race_map_variable3(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable m = ({integer: integer})::new()
    concurrently { function() {
            _ = m[1]
            ch.send(true)
        }() }
    m = ({integer: integer})::new()
    ch.receive()
}

export struct Big {
    x: [int32; 17],
}

export function test_race_map_lookup_part_key(mutable t: &testing::T) {
    let mutable k = &Big {}
    let mutable m = ({Big: boolean})::new()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            k.x[8] = 1
            ch.send(true)
        }() }
    _ = m[*k]
    ch.receive()
}

export function test_race_map_lookup_part_key2(mutable t: &testing::T) {
    let mutable k = &Big {}
    let mutable m = ({Big: boolean})::new()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            k.x[8] = 1
            ch.send(true)
        }() }
    (_, _) = m[*k]
    ch.receive()
}

export function test_race_map_delete_part_key(mutable t: &testing::T) {
    let mutable k = &Big {}
    let mutable m = ({Big: boolean})::new()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            k.x[8] = 1
            ch.send(true)
        }() }
    m.remove(*k)
    ch.receive()
}

export function test_race_map_insert_part_key(mutable t: &testing::T) {
    let mutable k = &Big {}
    let mutable m = ({Big: boolean})::new()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            k.x[8] = 1
            ch.send(true)
        }() }
    m[*k] = true
    ch.receive()
}

export function test_race_map_insert_part_val(mutable t: &testing::T) {
    let mutable v = &Big {}
    let mutable m = ({integer: Big})::new()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            v.x[8] = 1
            ch.send(true)
        }() }
    m[1] = *v
    ch.receive()
}

// Test for issue 7561.
export function test_race_map_assign_multiple_return(mutable t: &testing::T) {
    let mutable connect = function() -> (integer, Error) {
        return (42, nil)
    }
    let mutable conns = ({integer: [integer]})::new()
    conns[1] = ([integer]) { 0 }
    let mutable ch = Channel<boolean>::new(1)
    let mutable err: Error = nil
    _ = err
    concurrently { function() {
            (conns[1][0], err) = connect()
            ch.send(true)
        }() }
    let mutable x = conns[1][0]
    _ = x
    ch.receive()
}

// BigKey and BigVal must be larger than 256 bytes,
// so that compiler stores them indirectly.
export type BigKey = [&integer; 1000]

export struct BigVal {
    x: integer,
    y: [&integer; 1000],
}

export function test_race_map_big_key_access1(mutable t: &testing::T) {
    let mutable m = ({BigKey: integer})::new()
    let mutable k: BigKey = ([&integer; 1000])::zero()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            _ = m[k]
            ch.send(true)
        }() }
    k[30] = new(integer)
    ch.receive()
}

export function test_race_map_big_key_access2(mutable t: &testing::T) {
    let mutable m = ({BigKey: integer})::new()
    let mutable k: BigKey = ([&integer; 1000])::zero()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            (_, _) = m[k]
            ch.send(true)
        }() }
    k[30] = new(integer)
    ch.receive()
}

export function test_race_map_big_key_insert(mutable t: &testing::T) {
    let mutable m = ({BigKey: integer})::new()
    let mutable k: BigKey = ([&integer; 1000])::zero()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            m[k] = 1
            ch.send(true)
        }() }
    k[30] = new(integer)
    ch.receive()
}

export function test_race_map_big_key_delete(mutable t: &testing::T) {
    let mutable m = ({BigKey: integer})::new()
    let mutable k: BigKey = ([&integer; 1000])::zero()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            m.remove(k)
            ch.send(true)
        }() }
    k[30] = new(integer)
    ch.receive()
}

export function test_race_map_big_val_insert(mutable t: &testing::T) {
    let mutable m = ({integer: BigVal})::new()
    let mutable v: BigVal = BigVal {}
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            m[1] = v
            ch.send(true)
        }() }
    v.y[30] = new(integer)
    ch.receive()
}

export function test_race_map_big_val_access1(mutable t: &testing::T) {
    let mutable m = ({integer: BigVal})::new()
    let mutable v: BigVal = BigVal {}
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            v = m[1]
            ch.send(true)
        }() }
    v.y[30] = new(integer)
    ch.receive()
}

export function test_race_map_big_val_access2(mutable t: &testing::T) {
    let mutable m = ({integer: BigVal})::new()
    let mutable v: BigVal = BigVal {}
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            (v, _) = m[1]
            ch.send(true)
        }() }
    v.y[30] = new(integer)
    ch.receive()
}

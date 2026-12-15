// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import sync
import testing

export function test_race_slice_rw(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable a = ([integer])::with_length(2)
    concurrently { function() {
            a[1] = 1
            ch.send(true)
        }() }
    _ = a[1]
    ch.receive()
}

export function test_no_race_slice_rw(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable a = ([integer])::with_length(2)
    concurrently { function() {
            a[0] = 1
            ch.send(true)
        }() }
    _ = a[1]
    ch.receive()
}

export function test_race_slice_ww(mutable t: &testing::T) {
    let mutable a = ([integer])::with_length(10)
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            a[1] = 1
            ch.send(true)
        }() }
    a[1] = 2
    ch.receive()
}

export function test_no_race_array_ww(mutable t: &testing::T) {
    let mutable a: [integer; 5] = ([integer; 5])::zero()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            a[0] = 1
            ch.send(true)
        }() }
    a[1] = 2
    ch.receive()
}

export function test_race_array_ww(mutable t: &testing::T) {
    let mutable a: [integer; 5] = ([integer; 5])::zero()
    let mutable ch = Channel<boolean>::new(1)
    concurrently { function() {
            a[1] = 1
            ch.send(true)
        }() }
    a[1] = 2
    ch.receive()
}

export function test_no_race_slice_write_len(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable a = ([boolean])::with_length(1)
    concurrently { function() {
            a[0] = true
            ch.send(true)
        }() }
    _ = a.length()
    ch.receive()
}

export function test_no_race_slice_write_cap(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable a = ([uint64])::with_length(100)
    concurrently { function() {
            a[50] = 123
            ch.send(true)
        }() }
    _ = a.capacity()
    ch.receive()
}

export function test_race_slice_copy_read(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable a = ([integer])::with_length(10)
    let mutable b = ([integer])::with_length(10)
    concurrently { function() {
            _ = a[5]
            ch.send(true)
        }() }
    a.copy_from(b)
    ch.receive()
}

export function test_no_race_slice_write_copy(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable a = ([integer])::with_length(10)
    let mutable b = ([integer])::with_length(10)
    concurrently { function() {
            a[5] = 1
            ch.send(true)
        }() }
    a[..<5].copy_from(b[..<5])
    ch.receive()
}

export function test_race_slice_copy_write2(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable a = ([integer])::with_length(10)
    let mutable b = ([integer])::with_length(10)
    concurrently { function() {
            b[5] = 1
            ch.send(true)
        }() }
    a.copy_from(b)
    ch.receive()
}

export function test_race_slice_copy_write3(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable a = ([byte])::with_length(10)
    concurrently { function() {
            a[7] = 1
            ch.send(true)
        }() }
    a.copy_from("qwertyqwerty")
    ch.receive()
}

export function test_no_race_slice_copy_read(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable a = ([integer])::with_length(10)
    let mutable b = ([integer])::with_length(10)
    concurrently { function() {
            _ = b[5]
            ch.send(true)
        }() }
    a.copy_from(b)
    ch.receive()
}

export function test_race_pointer_slice_copy_read(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable a = ([&integer])::with_length(10)
    let mutable b = ([&integer])::with_length(10)
    concurrently { function() {
            _ = a[5]
            ch.send(true)
        }() }
    a.copy_from(b)
    ch.receive()
}

export function test_no_race_pointer_slice_write_copy(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable a = ([&integer])::with_length(10)
    let mutable b = ([&integer])::with_length(10)
    concurrently { function() {
            a[5] = new(integer)
            ch.send(true)
        }() }
    a[..<5].copy_from(b[..<5])
    ch.receive()
}

export function test_race_pointer_slice_copy_write2(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable a = ([&integer])::with_length(10)
    let mutable b = ([&integer])::with_length(10)
    concurrently { function() {
            b[5] = new(integer)
            ch.send(true)
        }() }
    a.copy_from(b)
    ch.receive()
}

export function test_no_race_pointer_slice_copy_read(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable a = ([&integer])::with_length(10)
    let mutable b = ([&integer])::with_length(10)
    concurrently { function() {
            _ = b[5]
            ch.send(true)
        }() }
    a.copy_from(b)
    ch.receive()
}

export function test_no_race_slice_write_slice2(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable a = ([float])::with_length(10)
    concurrently { function() {
            a[2] = 1.0
            ch.send(true)
        }() }
    _ = a[0..<5]
    ch.receive()
}

export function test_race_slice_write_slice(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable a = ([float])::with_length(10)
    concurrently { function() {
            a[2] = 1.0
            ch.send(true)
        }() }
    a = a[5..<10]
    ch.receive()
}

export function test_no_race_slice_write_slice(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable a = ([float])::with_length(10)
    concurrently { function() {
            a[2] = 1.0
            ch.send(true)
        }() }
    _ = a[5..<10]
    ch.receive()
}

export function test_no_race_slice_len_cap(mutable t: &testing::T) {
    let mutable ch = Channel<boolean>::new(1)
    let mutable a = ([struct {}])::with_length(10)
    concurrently { function() {
            _ = a.length()
            ch.send(true)
        }() }
    _ = a.capacity()
    ch.receive()
}

export function test_no_race_struct_slices_range_write(mutable t: &testing::T) {
    struct Str {
        a: [integer],
        b: [integer],
    }
    let mutable ch = Channel<boolean>::new(1)
    let mutable s: Str = Str {}
    s.a = ([integer])::with_length(10)
    s.b = ([integer])::with_length(10)
    concurrently { function() {
            for _ in s.a {
            }
            ch.send(true)
        }() }
    s.b[5] = 5
    ch.receive()
}

export function test_race_slice_different(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([integer])::with_length(10)
    let mutable s2 = s
    concurrently { function() {
            s[3] = 3
            c.send(true)
        }() }
    s2[3] = 3
    c.receive()
}

export function test_race_slice_range_write(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([integer])::with_length(10)
    concurrently { function() {
            s[3] = 3
            c.send(true)
        }() }
    for v in s {
        _ = v
    }
    c.receive()
}

export function test_no_race_slice_range_write(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([integer])::with_length(10)
    concurrently { function() {
            s[3] = 3
            c.send(true)
        }() }
    for _ in s {
    }
    c.receive()
}

export function test_race_slice_range_append(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([integer])::with_length(10)
    concurrently { function() {
            s = s.appending(3)
            c.send(true)
        }() }
    for _ in s {
    }
    c.receive()
}

export function test_no_race_slice_range_append(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([integer])::with_length(10)
    concurrently { function() {
            _ = s.appending(3)
            c.send(true)
        }() }
    for _ in s {
    }
    c.receive()
}

export function test_race_slice_var_write(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([integer])::with_length(10)
    concurrently { function() {
            s[3] = 3
            c.send(true)
        }() }
    s = ([integer])::with_length(20)
    c.receive()
}

export function test_race_slice_var_read(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([integer])::with_length(10)
    concurrently { function() {
            _ = s[3]
            c.send(true)
        }() }
    s = ([integer])::with_length(20)
    c.receive()
}

export function test_race_slice_var_range(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([integer])::with_length(10)
    concurrently { function() {
            for _ in s {
            }
            c.send(true)
        }() }
    s = ([integer])::with_length(20)
    c.receive()
}

export function test_race_slice_var_append(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([integer])::with_length(10)
    concurrently { function() {
            _ = s.appending(10)
            c.send(true)
        }() }
    s = ([integer])::with_length(20)
    c.receive()
}

export function test_race_slice_var_copy(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([integer])::with_length(10)
    concurrently { function() {
            let mutable s2 = ([integer])::with_length(10)
            s.copy_from(s2)
            c.send(true)
        }() }
    s = ([integer])::with_length(20)
    c.receive()
}

export function test_race_slice_var_copy2(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([integer])::with_length(10)
    concurrently { function() {
            let mutable s2 = ([integer])::with_length(10)
            s2.copy_from(s)
            c.send(true)
        }() }
    s = ([integer])::with_length(20)
    c.receive()
}

export function test_race_slice_append(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([integer])::with_length_and_capacity(10, 20)
    concurrently { function() {
            _ = s.appending(1)
            c.send(true)
        }() }
    _ = s.appending(2)
    c.receive()
}

export function test_race_slice_append_write(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([integer])::with_length(10)
    concurrently { function() {
            _ = s.appending(1)
            c.send(true)
        }() }
    s[0] = 42
    c.receive()
}

export function test_race_slice_append_slice(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([integer])::with_length(10)
    concurrently { function() {
            let mutable s2 = ([integer])::with_length(10)
            _ = s.extend(s2)
            c.send(true)
        }() }
    s[0] = 42
    c.receive()
}

export function test_race_slice_append_slice2(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([integer])::with_length(10)
    let mutable s2foobar = ([integer])::with_length(10)
    concurrently { function() {
            _ = s.extend(s2foobar)
            c.send(true)
        }() }
    s2foobar[5] = 42
    c.receive()
}

export function test_race_slice_append_string(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([byte])::with_length(10)
    concurrently { function() {
            _ = s.extend("qwerty")
            c.send(true)
        }() }
    s[0] = 42
    c.receive()
}

export function test_race_pointer_slice_append(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([&integer])::with_length_and_capacity(10, 20)
    concurrently { function() {
            _ = s.appending(new(integer))
            c.send(true)
        }() }
    _ = s.appending(new(integer))
    c.receive()
}

export function test_race_pointer_slice_append_write(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([&integer])::with_length(10)
    concurrently { function() {
            _ = s.appending(new(integer))
            c.send(true)
        }() }
    s[0] = new(integer)
    c.receive()
}

export function test_race_pointer_slice_append_slice(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([&integer])::with_length(10)
    concurrently { function() {
            let mutable s2 = ([&integer])::with_length(10)
            _ = s.extend(s2)
            c.send(true)
        }() }
    s[0] = new(integer)
    c.receive()
}

export function test_race_pointer_slice_append_slice2(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([&integer])::with_length(10)
    let mutable s2foobar = ([&integer])::with_length(10)
    concurrently { function() {
            _ = s.extend(s2foobar)
            c.send(true)
        }() }
    println("WRITE:", &s2foobar[5])
    s2foobar[5] = nil
    c.receive()
}

export function test_no_race_slice_index_access(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([integer])::with_length(10)
    let mutable v = 0
    concurrently { function() {
            _ = v
            c.send(true)
        }() }
    s[v] = 1
    c.receive()
}

export function test_no_race_slice_index_access2(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([integer])::with_length(10)
    let mutable v = 0
    concurrently { function() {
            _ = v
            c.send(true)
        }() }
    _ = s[v]
    c.receive()
}

export function test_race_slice_index_access(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([integer])::with_length(10)
    let mutable v = 0
    concurrently { function() {
            v = 1
            c.send(true)
        }() }
    s[v] = 1
    c.receive()
}

export function test_race_slice_index_access2(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([integer])::with_length(10)
    let mutable v = 0
    concurrently { function() {
            v = 1
            c.send(true)
        }() }
    _ = s[v]
    c.receive()
}

export function test_race_slice_byte_to_string(mutable t: &testing::T) {
    let mutable c = Channel<string>::new()
    let mutable s = ([byte])::with_length(10)
    concurrently { function() {
            c.send((s as string))
        }() }
    s[0] = 42
    c.receive()
}

export function test_race_slice_rune_to_string(mutable t: &testing::T) {
    let mutable c = Channel<string>::new()
    let mutable s = ([character])::with_length(10)
    concurrently { function() {
            c.send((s as string))
        }() }
    s[9] = 42
    c.receive()
}

export function test_race_concat_string(mutable t: &testing::T) {
    let mutable s = "hello"
    let mutable c = Channel<string>::new(1)
    concurrently { function() {
            c.send(s + " world")
        }() }
    s = "world"
    c.receive()
}

export function test_race_compare_string(mutable t: &testing::T) {
    let mutable s1 = "hello"
    let mutable s2 = "world"
    let mutable c = Channel<boolean>::new(1)
    concurrently { function() {
            c.send(s1 == s2)
        }() }
    s1 = s2
    c.receive()
}

export function test_race_slice3(mutable t: &testing::T) {
    let mutable done = Channel<boolean>::new()
    let mutable x = ([integer])::with_length(10)
    let mutable i = 2
    concurrently { function() {
            i = 3
            done.send(true)
        }() }
    _ = x[..<i][..<1]
    done.receive()
}

let mutable saved: string

export function test_race_slice4(mutable t: &testing::T) {
    let mutable data = ("hello there" as [byte])
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    wg.add(1)
    concurrently { function() {
            _ = (data as string)
            wg.done()
        }() }
    data.copy_from(data[2..])
    wg.wait()
}

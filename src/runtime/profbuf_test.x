// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/profbuf_test.go
module runtime_test

import fmt
import regexp
import runtime
import runtime as .
import slices
import sync
import testing
import time
import unsafe

//go:linkname test_prof_buf runtime.TestProfBuf
export function test_prof_buf(mutable t: &testing::T) {
    const HDR_SIZE = 2
    let write = function(t: &testing::T, b: &ProfBuf, mutable tag: unsafe::Pointer, now: int64, hdr: [uint64], stk: [uintptr]) {
        b.write(&tag, now, hdr, stk)
    }
    let read = function(mutable t: &testing::T, b: &ProfBuf, data: [uint64], tags: [unsafe::Pointer]) {
        let (rdata, rtags, eof) = b.read(prof_buf_non_blocking)
        if not slices::equal(rdata, data) or not slices::equal(rtags, tags) {
            t.fatalf("unexpected profile read:\nhave data %#x\nwant data %#x\nhave tags %#x\nwant tags %#x", rdata, data, rtags, tags)
        }
        if eof {
            t.fatalf("unexpected eof")
        }
    }
    let read_block = function(mutable t: &testing::T, b: &ProfBuf, data: [uint64], tags: [unsafe::Pointer]) -> () -> unit {
        let c = Channel<integer>::new()
        concurrently { function() {
            let eof = data == nil
            let (rdata, rtags, reof) = b.read(prof_buf_blocking)
            if not slices::equal(rdata, data) or not slices::equal(rtags, tags) or reof != eof {
                t.errorf("unexpected profile read:\nhave data %#x\nwant data %#x\nhave tags %#x\nwant tags %#x\nhave eof=%v, want %v", rdata, data, rtags, tags, reof, eof)
            }
            c.send(1)
        }() }
        time::sleep(10 * time::MILLISECOND)
        return function() {
            c.receive()
        }
    }
    let read_eof = function(mutable t: &testing::T, b: &ProfBuf) {
        let (mutable rdata, mutable rtags, mutable eof) = b.read(prof_buf_blocking)
        if rdata != nil or rtags != nil or not eof {
            t.errorf("unexpected profile read: %#x, %#x, eof=%v; want nil, nil, eof=true", rdata, rtags, eof)
        }
        (rdata, rtags, eof) = b.read(prof_buf_non_blocking)
        if rdata != nil or rtags != nil or not eof {
            t.errorf("unexpected profile read (non-blocking): %#x, %#x, eof=%v; want nil, nil, eof=true", rdata, rtags, eof)
        }
    }
    let mutable my_tags = ([byte])::with_length(100)
    t.logf("myTags is %p", &my_tags[0])
    t.run("BasicWriteRead", function(t: &testing::T) {
        let b = new_prof_buf(2, 11, 1)
        write(t, b, (&my_tags[0]) as unsafe::Pointer, 1, [2, 3], [4, 5, 6, 7, 8, 9])
        read(t, b, [10, 1, 2, 3, 4, 5, 6, 7, 8, 9], [(&my_tags[0]) as unsafe::Pointer])
        read(t, b, nil, nil)
        write(t, b, (&my_tags[2]) as unsafe::Pointer, 99, [101, 102], [201, 202, 203, 204])
        read(t, b, [8, 99, 101, 102, 201, 202, 203, 204], [(&my_tags[2]) as unsafe::Pointer])
    })
    t.run("ReadMany", function(t: &testing::T) {
        let b = new_prof_buf(2, 50, 50)
        write(t, b, (&my_tags[0]) as unsafe::Pointer, 1, [2, 3], [4, 5, 6, 7, 8, 9])
        write(t, b, (&my_tags[2]) as unsafe::Pointer, 99, [101, 102], [201, 202, 203, 204])
        write(t, b, (&my_tags[1]) as unsafe::Pointer, 500, [502, 504], [506])
        read(t, b, [10, 1, 2, 3, 4, 5, 6, 7, 8, 9, 8, 99, 101, 102, 201, 202, 203, 204, 5, 500, 502, 504, 506], [(&my_tags[0]) as unsafe::Pointer, (&my_tags[2]) as unsafe::Pointer, (&my_tags[1]) as unsafe::Pointer])
    })
    t.run("ReadManyShortData", function(t: &testing::T) {
        let b = new_prof_buf(2, 50, 50)
        write(t, b, (&my_tags[0]) as unsafe::Pointer, 1, [2, 3], [4, 5, 6, 7, 8, 9])
        write(t, b, (&my_tags[2]) as unsafe::Pointer, 99, [101, 102], [201, 202, 203, 204])
        read(t, b, [10, 1, 2, 3, 4, 5, 6, 7, 8, 9, 8, 99, 101, 102, 201, 202, 203, 204], [(&my_tags[0]) as unsafe::Pointer, (&my_tags[2]) as unsafe::Pointer])
    })
    t.run("ReadManyShortTags", function(t: &testing::T) {
        let b = new_prof_buf(2, 50, 50)
        write(t, b, (&my_tags[0]) as unsafe::Pointer, 1, [2, 3], [4, 5, 6, 7, 8, 9])
        write(t, b, (&my_tags[2]) as unsafe::Pointer, 99, [101, 102], [201, 202, 203, 204])
        read(t, b, [10, 1, 2, 3, 4, 5, 6, 7, 8, 9, 8, 99, 101, 102, 201, 202, 203, 204], [(&my_tags[0]) as unsafe::Pointer, (&my_tags[2]) as unsafe::Pointer])
    })
    t.run("ReadAfterOverflow1", function(t: &testing::T) {
        let b = new_prof_buf(2, 16, 5)
        write(t, b, (&my_tags[0]) as unsafe::Pointer, 1, [2, 3], [4, 5, 6, 7, 8, 9])
        read(t, b, [10, 1, 2, 3, 4, 5, 6, 7, 8, 9], [(&my_tags[0]) as unsafe::Pointer])
        write(t, b, (&my_tags[0]) as unsafe::Pointer, 1, [2, 3], [4, 5])
        read(t, b, [6, 1, 2, 3, 4, 5], [(&my_tags[0]) as unsafe::Pointer])
        write(t, b, (&my_tags[2]) as unsafe::Pointer, 99, [101, 102], [201, 202, 203, 204, 205, 206, 207, 208, 209])
        {
            let mutable i = 0
            while i < 299 {
                write(t, b, (&my_tags[3]) as unsafe::Pointer, (100 + i) as int64, [101, 102], [201, 202, 203, 204])
                i += 1
            }
        }
        write(t, b, (&my_tags[1]) as unsafe::Pointer, 500, [502, 504], [506])
        read(t, b, [5, 99, 0, 0, 300, 5, 500, 502, 504, 506], [nil, (&my_tags[1]) as unsafe::Pointer])
    })
    t.run("ReadAfterOverflow2", function(t: &testing::T) {
        let b = new_prof_buf(2, 16, 5)
        write(t, b, (&my_tags[0]) as unsafe::Pointer, 1, [2, 3], [4, 5, 6, 7, 8, 9])
        write(t, b, (&my_tags[2]) as unsafe::Pointer, 99, [101, 102], [201, 202, 203, 204, 205, 206, 207, 208, 209, 210, 211, 212, 213])
        {
            let mutable i = 0
            while i < 299 {
                write(t, b, (&my_tags[3]) as unsafe::Pointer, 100, [101, 102], [201, 202, 203, 204])
                i += 1
            }
        }
        read(t, b, [10, 1, 2, 3, 4, 5, 6, 7, 8, 9], [(&my_tags[0]) as unsafe::Pointer])
        write(t, b, (&my_tags[1]) as unsafe::Pointer, 500, [502, 504], [])
        read(t, b, [5, 99, 0, 0, 301], [nil])
        write(t, b, (&my_tags[1]) as unsafe::Pointer, 500, [502, 505], [506])
        read(t, b, [5, 500, 502, 505, 506], [(&my_tags[1]) as unsafe::Pointer])
    })
    t.run("ReadAtEndAfterOverflow", function(t: &testing::T) {
        let b = new_prof_buf(2, 12, 5)
        write(t, b, (&my_tags[0]) as unsafe::Pointer, 1, [2, 3], [4, 5, 6, 7, 8, 9])
        write(t, b, (&my_tags[2]) as unsafe::Pointer, 99, [101, 102], [201, 202, 203, 204])
        {
            let mutable i = 0
            while i < 299 {
                write(t, b, (&my_tags[3]) as unsafe::Pointer, 100, [101, 102], [201, 202, 203, 204])
                i += 1
            }
        }
        read(t, b, [10, 1, 2, 3, 4, 5, 6, 7, 8, 9], [(&my_tags[0]) as unsafe::Pointer])
        read(t, b, [5, 99, 0, 0, 300], [nil])
        write(t, b, (&my_tags[1]) as unsafe::Pointer, 500, [502, 504], [506])
        read(t, b, [5, 500, 502, 504, 506], [(&my_tags[1]) as unsafe::Pointer])
    })
    t.run("BlockingWriteRead", function(t: &testing::T) {
        let b = new_prof_buf(2, 11, 1)
        let mutable wait = read_block(t, b, [10, 1, 2, 3, 4, 5, 6, 7, 8, 9], [(&my_tags[0]) as unsafe::Pointer])
        write(t, b, (&my_tags[0]) as unsafe::Pointer, 1, [2, 3], [4, 5, 6, 7, 8, 9])
        wait()
        wait = read_block(t, b, [8, 99, 101, 102, 201, 202, 203, 204], [(&my_tags[2]) as unsafe::Pointer])
        time::sleep(10 * time::MILLISECOND)
        write(t, b, (&my_tags[2]) as unsafe::Pointer, 99, [101, 102], [201, 202, 203, 204])
        wait()
        wait = read_block(t, b, nil, nil)
        b.close()
        wait()
        wait = read_block(t, b, nil, nil)
        wait()
        read_eof(t, b)
    })
    t.run("DataWraparound", function(t: &testing::T) {
        let b = new_prof_buf(2, 16, 1024)
        {
            let mutable i = 0
            while i < 10 {
                write(t, b, (&my_tags[0]) as unsafe::Pointer, 1, [2, 3], [4, 5, 6, 7, 8, 9])
                read(t, b, [10, 1, 2, 3, 4, 5, 6, 7, 8, 9], [(&my_tags[0]) as unsafe::Pointer])
                read(t, b, nil, nil)
                i += 1
            }
        }
    })
    t.run("TagWraparound", function(t: &testing::T) {
        let b = new_prof_buf(2, 1024, 2)
        {
            let mutable i = 0
            while i < 10 {
                write(t, b, (&my_tags[0]) as unsafe::Pointer, 1, [2, 3], [4, 5, 6, 7, 8, 9])
                read(t, b, [10, 1, 2, 3, 4, 5, 6, 7, 8, 9], [(&my_tags[0]) as unsafe::Pointer])
                read(t, b, nil, nil)
                i += 1
            }
        }
    })
    t.run("BothWraparound", function(t: &testing::T) {
        let b = new_prof_buf(2, 16, 2)
        {
            let mutable i = 0
            while i < 10 {
                write(t, b, (&my_tags[0]) as unsafe::Pointer, 1, [2, 3], [4, 5, 6, 7, 8, 9])
                read(t, b, [10, 1, 2, 3, 4, 5, 6, 7, 8, 9], [(&my_tags[0]) as unsafe::Pointer])
                read(t, b, nil, nil)
                i += 1
            }
        }
    })
}

//go:linkname test_prof_buf_double_wakeup runtime.TestProfBufDoubleWakeup
export function test_prof_buf_double_wakeup(t: &testing::T) {
    let b = new_prof_buf(2, 16, 2)
    concurrently { function() {
        for _ in 0..<1000 {
            b.write(nil, 1, [5, 6], [7, 8])
        }
        b.close()
    }() }
    loop {
        let (_, _, eof) = b.read(prof_buf_blocking)
        if eof {
            return
        }
    }
}

//go:linkname test_prof_buf_wakeup runtime.TestProfBufWakeup
export function test_prof_buf_wakeup(mutable t: &testing::T) {
    let b = new_prof_buf(2, 16, 2)
    let mutable wg = sync::WaitGroup {}
    wg.go(function() {
        let mutable read = 0
        loop {
            let (rdata, _, eof) = b.read(prof_buf_blocking)
            if read == 0 and rdata.length() < 8 {
                t.errorf("first wake up at less than half full, got %x", rdata)
            }
            read += rdata.length()
            if eof {
                return
            }
        }
    })
    let mutable wait_status: string = ""
    when runtime::GOOS is {
        "js" => {
            wait_status = "waiting"
        }
        "wasip1" => {
            wait_status = "runnable"
        }
        _ => {
            wait_status = "syscall"
        }
    }
    await_blocked_goroutine(wait_status, "TestProfBufWakeup.func1")
    b.write(nil, 1, [1, 2], [3, 4])
    await_blocked_goroutine(wait_status, "TestProfBufWakeup.func1")
    b.write(nil, 1, [5, 6], [7, 8])
    b.close()
    wg.wait()
}

//go:linkname await_blocked_goroutine runtime.awaitBlockedGoroutine
// see also runtime/pprof tests
function await_blocked_goroutine(state: string, f_name: string) {
    let re = fmt::sprintf("(?m)^goroutine \\d+ \\[%s.*\\]:\\n(?:.+\\n\\t.+\\n)*runtime_test\\.%s", regexp::quote_meta(state), f_name)
    let mutable r = regexp::must_compile(re)
    let mutable buf = ([byte])::with_length(64 << 10)
    loop {
        gosched()
        let n = stack(buf, true)
        if n == buf.length() {
            buf = ([byte])::with_length(2 * buf.length())
            continue
        }
        const COUNT = 1
        if r.find_all(buf[..<n], -1).length() >= COUNT {
            return
        }
    }
}

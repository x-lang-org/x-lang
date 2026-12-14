// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/bufio/bufio_test.go
module bufio_test

import bufio as .
import bytes
import errors
import fmt
import internal.asan
import io
import math.rand
import strconv
import strings
import testing
import testing.iotest
import time
import unicode.utf8

// Reads from a reader and rot13s the result.
struct Rot13Reader {
    r: io::Reader,
}

function new_rot13_reader(r: io::Reader) -> &Rot13Reader {
    let mutable r13 = &Rot13Reader {}
    r13.r = r
    return r13
}

export function (r13: &Rot13Reader).read(mutable p: [byte]) -> (integer, Error) {
    let (n, err) = r13.r.read(p)
    {
        let mutable i = 0
        while i < n {
            let c = p[i] | 0x20
            if 'a' <= c and c <= 'm' {
                p[i] += 13
            } else if 'n' <= c and c <= 'z' {
                p[i] -= 13
            }
            i += 1
        }
    }
    return (n, err)
}

// Call ReadByte to accumulate the text of a file
function read_bytes(mutable buf: &Reader) -> string {
    let mutable b: [byte; 1000] = ([byte; 1000])::zero()
    let mutable nb = 0
    loop {
        let (c, err) = buf.read_byte()
        if err == io::eof {
            break
        }
        if err == nil {
            b[nb] = c
            nb += 1
        } else if err != iotest::err_timeout {
            panic("Data: " + err.error())
        }
    }
    return b[0..<nb] as string
}

export function test_reader_simple(mutable t: &testing::T) {
    let data = "hello world"
    let mutable b = new_reader(strings::new_reader(data))
    {
        let s = read_bytes(b)
        if s != "hello world" {
            t.common.errorf("simple hello world test failed: got %q", s)
        }
    }
    b = new_reader(new_rot13_reader(strings::new_reader(data)))
    {
        let s = read_bytes(b)
        if s != "uryyb jbeyq" {
            t.common.errorf("rot13 hello world test failed: got %q", s)
        }
    }
}

struct ReadMaker {
    name: string,
    fn: (io::Reader) -> io::Reader,
}

let read_makers: [ReadMaker] = [ReadMaker { name: "full", fn: function(r: io::Reader) -> io::Reader {
    return r
} }, ReadMaker { name: "byte", fn: iotest::one_byte_reader }, ReadMaker { name: "half", fn: iotest::half_reader }, ReadMaker { name: "data+err", fn: iotest::data_err_reader }, ReadMaker { name: "timeout", fn: iotest::timeout_reader }]

// Call ReadString (which ends up calling everything else)
// to accumulate the text of a file.
function read_lines(mutable b: &Reader) -> string {
    let mutable s = ""
    loop {
        let (s1, err) = b.read_string('\n')
        if err == io::eof {
            break
        }
        if err != nil and err != iotest::err_timeout {
            panic("GetLines: " + err.error())
        }
        s += s1
    }
    return s
}

// Call Read to accumulate the text of a file
function reads(mutable buf: &Reader, m: integer) -> string {
    let b: [byte; 1000] = ([byte; 1000])::zero()
    let mutable nb = 0
    loop {
        let (n, err) = buf.read(b[nb..<nb + m])
        nb += n
        if err == io::eof {
            break
        }
    }
    return b[0..<nb] as string
}

struct BufReader {
    name: string,
    fn: (&Reader) -> string,
}

let bufreaders: [BufReader] = [BufReader { name: "1", fn: function(b: &Reader) -> string {
    return reads(b, 1)
} }, BufReader { name: "2", fn: function(b: &Reader) -> string {
    return reads(b, 2)
} }, BufReader { name: "3", fn: function(b: &Reader) -> string {
    return reads(b, 3)
} }, BufReader { name: "4", fn: function(b: &Reader) -> string {
    return reads(b, 4)
} }, BufReader { name: "5", fn: function(b: &Reader) -> string {
    return reads(b, 5)
} }, BufReader { name: "7", fn: function(b: &Reader) -> string {
    return reads(b, 7)
} }, BufReader { name: "bytes", fn: read_bytes }, BufReader { name: "lines", fn: read_lines }]

const MIN_READ_BUFFER_SIZE = 16

let bufsizes = [0, MIN_READ_BUFFER_SIZE, 23, 32, 46, 64, 93, 128, 1024, 4096]

export function test_reader(mutable t: &testing::T) {
    let mutable texts: [string; 31] = ([string; 31])::zero()
    let mutable str = ""
    let mutable all = ""
    {
        let mutable i = 0
        while i < texts.length() - 1 {
            texts[i] = str + "\n"
            all += texts[i]
            str += (i % 26 + 'a') as character as string
            i += 1
        }
    }
    texts[texts.length() - 1] = all
    {
        let mutable h = 0
        while h < texts.length() {
            let text = texts[h]
            {
                let mutable i = 0
                while i < read_makers.length() {
                    {
                        let mutable j = 0
                        while j < bufreaders.length() {
                            {
                                let mutable k = 0
                                while k < bufsizes.length() {
                                    let readmaker = read_makers[i]
                                    let bufreader = bufreaders[j]
                                    let bufsize = bufsizes[k]
                                    let read = readmaker.fn(strings::new_reader(text))
                                    let buf = new_reader_size(read, bufsize)
                                    let s = bufreader.fn(buf)
                                    if s != text {
                                        t.common.errorf("reader=%s fn=%s bufsize=%d want=%q got=%q", readmaker.name, bufreader.name, bufsize, text, s)
                                    }
                                    k += 1
                                }
                            }
                            j += 1
                        }
                    }
                    i += 1
                }
            }
            h += 1
        }
    }
}

struct ZeroReader {}

export function (ZeroReader).read(p: [byte]) -> (integer, Error) {
    return (0, nil)
}

export function test_zero_reader(mutable t: &testing::T) {
    let z = ZeroReader {}
    let mutable r = new_reader(z)
    let c = Channel<Error>::new()
    concurrently { function() {
        let (_, err) = r.read_byte()
        c.send(err)
    }() }
    wait race {
        let err = c.receive() => {
            if err == nil {
                t.common.error("error expected")
            } else if err != io::err_no_progress {
                t.common.error("unexpected error:", err)
            }
        }
        time::after(time::SECOND).receive() => {
            t.common.error("test timed out (endless loop in ReadByte?)")
        }
    }
}

// A StringReader delivers its data one string segment at a time via Read.
export struct StringReader {
    data: [string],
    step: integer,
}

export function (mutable r: &StringReader).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if r.step < r.data.length() {
        let s = r.data[r.step]
        n = p.copy_from(s)
        r.step += 1
    } else {
        err = io::eof
    }
    return (n, err)
}

function read_rune_segments(mutable t: &testing::T, segments: [string]) {
    let mutable got = ""
    let want = strings::join(segments, "")
    let mutable r = new_reader(&StringReader { data: segments })
    loop {
        let (r, _, err) = r.read_rune()
        if err != nil {
            if err != io::eof {
                return
            }
            break
        }
        got += r as string
    }
    if got != want {
        t.common.errorf("segments=%v got=%s want=%s", segments, got, want)
    }
}

let segment_list: [[string]] = [
    [], [""], ["日", "本語"], ["\u65e5", "\u672c", "\u8a9e"],
    ["\U000065e5", "\U0000672c", "\U00008a9e"],
    ["\xe6", "\x97\xa5\xe6", "\x9c\xac\xe8\xaa\x9e"], ["Hello", ", ", "World", "!"],
    ["Hello", ", ", "", "World", "!"]
]

export function test_read_rune(t: &testing::T) {
    for s in segment_list {
        read_rune_segments(t, s)
    }
}

export function test_unread_rune(mutable t: &testing::T) {
    let segments = ["Hello, world:", "日本語"]
    let mutable r = new_reader(&StringReader { data: segments })
    let mutable got = ""
    let want = strings::join(segments, "")
    loop {
        let (r1, _, mutable err) = r.read_rune()
        if err != nil {
            if err != io::eof {
                t.common.error("unexpected error on ReadRune:", err)
            }
            break
        }
        got += r1 as string
        {
            err = r.unread_rune()
            if err != nil {
                t.common.fatal("unexpected error on UnreadRune:", err)
            }
        }
        let mutable r2: int32 = '\0'
        (r2, _, err) = r.read_rune()
        if err != nil {
            t.common.fatal("unexpected error reading after unreading:", err)
        }
        if r1 != r2 {
            t.common.fatalf("incorrect rune after unread: got %c, want %c", r1, r2)
        }
    }
    if got != want {
        t.common.errorf("got %q, want %q", got, want)
    }
}

export function test_no_unread_rune_after_peek(mutable t: &testing::T) {
    let mutable br = new_reader(strings::new_reader("example"))
    br.read_rune()
    br.peek(1)
    {
        let err = br.unread_rune()
        if err == nil {
            t.common.error("UnreadRune didn't fail after Peek")
        }
    }
}

export function test_no_unread_byte_after_peek(mutable t: &testing::T) {
    let mutable br = new_reader(strings::new_reader("example"))
    br.read_byte()
    br.peek(1)
    {
        let err = br.unread_byte()
        if err == nil {
            t.common.error("UnreadByte didn't fail after Peek")
        }
    }
}

export function test_no_unread_rune_after_discard(mutable t: &testing::T) {
    let mutable br = new_reader(strings::new_reader("example"))
    br.read_rune()
    br.discard(1)
    {
        let err = br.unread_rune()
        if err == nil {
            t.common.error("UnreadRune didn't fail after Discard")
        }
    }
}

export function test_no_unread_byte_after_discard(mutable t: &testing::T) {
    let mutable br = new_reader(strings::new_reader("example"))
    br.read_byte()
    br.discard(1)
    {
        let err = br.unread_byte()
        if err == nil {
            t.common.error("UnreadByte didn't fail after Discard")
        }
    }
}

export function test_no_unread_rune_after_write_to(mutable t: &testing::T) {
    let mutable br = new_reader(strings::new_reader("example"))
    br.write_to(io::discard)
    {
        let err = br.unread_rune()
        if err == nil {
            t.common.error("UnreadRune didn't fail after WriteTo")
        }
    }
}

export function test_no_unread_byte_after_write_to(mutable t: &testing::T) {
    let mutable br = new_reader(strings::new_reader("example"))
    br.write_to(io::discard)
    {
        let err = br.unread_byte()
        if err == nil {
            t.common.error("UnreadByte didn't fail after WriteTo")
        }
    }
}

export function test_unread_byte(mutable t: &testing::T) {
    let segments = ["Hello, ", "world"]
    let mutable r = new_reader(&StringReader { data: segments })
    let mutable got = ""
    let want = strings::join(segments, "")
    loop {
        let (b1, mutable err) = r.read_byte()
        if err != nil {
            if err != io::eof {
                t.common.error("unexpected error on ReadByte:", err)
            }
            break
        }
        got += b1 as string
        {
            err = r.unread_byte()
            if err != nil {
                t.common.fatal("unexpected error on UnreadByte:", err)
            }
        }
        let mutable b2: byte = 0
        (b2, err) = r.read_byte()
        if err != nil {
            t.common.fatal("unexpected error reading after unreading:", err)
        }
        if b1 != b2 {
            t.common.fatalf("incorrect byte after unread: got %q, want %q", b1, b2)
        }
    }
    if got != want {
        t.common.errorf("got %q, want %q", got, want)
    }
}

export function test_unread_byte_multiple(mutable t: &testing::T) {
    let segments = ["Hello, ", "world"]
    let data = strings::join(segments, "")
    {
        let mutable n = 0
        while n <= data.length() {
            let mutable r = new_reader(&StringReader { data: segments })
            {
                let mutable i = 0
                while i < n {
                    let (b, err) = r.read_byte()
                    if err != nil {
                        t.common.fatalf("n = %d: unexpected error on ReadByte: %v", n, err)
                    }
                    if b != data[i] {
                        t.common.fatalf("n = %d: incorrect byte returned from ReadByte: got %q, want %q", n, b, data[i])
                    }
                    i += 1
                }
            }
            if n > 0 {
                {
                    let err = r.unread_byte()
                    if err != nil {
                        t.common.errorf("n = %d: unexpected error on UnreadByte: %v", n, err)
                    }
                }
            }
            {
                let err = r.unread_byte()
                if err == nil {
                    t.common.errorf("n = %d: expected error on UnreadByte", n)
                }
            }
            n += 1
        }
    }
}

export function test_unread_byte_others(mutable t: &testing::T) {
    let readers: [(&Reader, byte) -> ([byte], Error)] = [&Reader::read_bytes, &Reader::read_slice, function(mutable r: &Reader, delim: byte) -> ([byte], Error) {
        let (data, err) = r.read_string(delim)
        return (data as [byte], err)
    }]
    for (rno, read) in readers {
        // Some input data that is longer than the minimum reader buffer size.
        const N = 10
        let mutable buf = bytes::Buffer {}
        {
            let mutable i = 0
            while i < N {
                buf.write_string("abcdefg")
                i += 1
            }
        }
        let mutable r = new_reader_size(&buf, MIN_READ_BUFFER_SIZE)
        let read_to = function(delim: byte, want: string) {
            let (data, err) = read(r, delim)
            if err != nil {
                t.common.fatalf("#%d: unexpected error reading to %c: %v", rno, delim, err)
            }
            {
                let got = data as string
                if got != want {
                    t.common.fatalf("#%d: got %q, want %q", rno, got, want)
                }
            }
        }
        {
            let mutable i = 0
            while i < N {
                read_to('d', "abcd")
                {
                    let mutable j = 0
                    while j < 3 {
                        {
                            let err = r.unread_byte()
                            if err != nil {
                                t.common.fatalf("#%d: unexpected error on UnreadByte: %v", rno, err)
                            }
                        }
                        read_to('d', "d")
                        j += 1
                    }
                }
                read_to('g', "efg")
                i += 1
            }
        }
        let (_, err) = r.read_byte()
        if err != io::eof {
            t.common.errorf("#%d: got error %v; want EOF", rno, err)
        }
    }
}

// Test that UnreadRune fails if the preceding operation was not a ReadRune.
export function test_unread_rune_error(mutable t: &testing::T) {
    let buf = ([byte])::with_length(3)
    let mutable r = new_reader(&StringReader { data: ["日本語日本語日本語"] })
    if r.unread_rune() == nil {
        t.common.error("expected error on UnreadRune from fresh buffer")
    }
    let (_, _, mutable err) = r.read_rune()
    if err != nil {
        t.common.error("unexpected error on ReadRune (1):", err)
    }
    {
        err = r.unread_rune()
        if err != nil {
            t.common.error("unexpected error on UnreadRune (1):", err)
        }
    }
    if r.unread_rune() == nil {
        t.common.error("expected error after UnreadRune (1)")
    }
    (_, _, err) = r.read_rune()
    if err != nil {
        t.common.error("unexpected error on ReadRune (2):", err)
    }
    (_, err) = r.read(buf)
    if err != nil {
        t.common.error("unexpected error on Read (2):", err)
    }
    if r.unread_rune() == nil {
        t.common.error("expected error after Read (2)")
    }
    (_, _, err) = r.read_rune()
    if err != nil {
        t.common.error("unexpected error on ReadRune (2):", err)
    }
    for _ in 0..<buf.length() {
        (_, err) = r.read_byte()
        if err != nil {
            t.common.error("unexpected error on ReadByte (2):", err)
        }
    }
    if r.unread_rune() == nil {
        t.common.error("expected error after ReadByte")
    }
    (_, _, err) = r.read_rune()
    if err != nil {
        t.common.error("unexpected error on ReadRune (3):", err)
    }
    (_, err) = r.read_byte()
    if err != nil {
        t.common.error("unexpected error on ReadByte (3):", err)
    }
    err = r.unread_byte()
    if err != nil {
        t.common.error("unexpected error on UnreadByte (3):", err)
    }
    if r.unread_rune() == nil {
        t.common.error("expected error after UnreadByte (3)")
    }
    (_, _, err) = r.read_rune()
    if err != nil {
        t.common.error("unexpected error on ReadRune (4):", err)
    }
    (_, err) = r.read_slice(0)
    if err != io::eof {
        t.common.error("unexpected error on ReadSlice (4):", err)
    }
    if r.unread_rune() == nil {
        t.common.error("expected error after ReadSlice (4)")
    }
}

export function test_unread_rune_at_eof(mutable t: &testing::T) {
    let mutable r = new_reader(strings::new_reader("x"))
    r.read_rune()
    r.read_rune()
    r.unread_rune()
    let (_, _, err) = r.read_rune()
    if err == nil {
        t.common.error("expected error at EOF")
    } else if err != io::eof {
        t.common.error("expected EOF; got", err)
    }
}

export function test_read_write_rune(mutable t: &testing::T) {
    const N_RUNE = 1000
    let byte_buf = &bytes::Buffer {}
    let mutable w = new_writer(byte_buf)
    let buf = ([byte])::with_length(utf8::UTF_MAX)
    {
        let mutable r = 0 as character
        while r < N_RUNE {
            let size = utf8::encode_rune(buf, r)
            let (nbytes, err) = w.write_rune(r)
            if err != nil {
                t.common.fatalf("WriteRune(0x%x) error: %s", r, err)
            }
            if nbytes != size {
                t.common.fatalf("WriteRune(0x%x) expected %d, got %d", r, size, nbytes)
            }
            r += 1
        }
    }
    w.flush()
    let mutable r = new_reader(byte_buf)
    {
        let mutable r1 = 0 as character
        while r1 < N_RUNE {
            let size = utf8::encode_rune(buf, r1)
            let (nr, nbytes, err) = r.read_rune()
            if nr != r1 or nbytes != size or err != nil {
                t.common.fatalf("ReadRune(0x%x) got 0x%x,%d not 0x%x,%d (err=%s)", r1, nr, nbytes, r1, size, err)
            }
            r1 += 1
        }
    }
}

export function test_write_invalid_rune(mutable t: &testing::T) {
    for r in [-1, utf8::MAX_RUNE + 1] {
        let mutable buf = strings::Builder {}
        let mutable w = new_writer(&buf)
        w.write_rune(r)
        w.flush()
        {
            let s = buf.string()
            if s != "\uFFFD" {
                t.common.errorf("WriteRune(%d) wrote %q, not replacement character", r, s)
            }
        }
    }
}

export function test_read_string_allocs(mutable t: &testing::T) {
    if asan::ENABLED {
        t.common.skip("test allocates more with -asan; see #70079")
    }
    let mutable r = strings::new_reader("       foo       foo        42        42        42        42        42        42        42        42       4.2       4.2       4.2       4.2\n")
    let mutable buf = new_reader(r)
    let allocs = testing::allocs_per_run(100, function() {
        r.seek(0, io::SEEK_START)
        buf.reset(r)
        let (_, err) = buf.read_string('\n')
        if err != nil {
            t.common.fatal(err)
        }
    })
    if allocs != 1 {
        t.common.errorf("Unexpected number of allocations, got %f, want 1", allocs)
    }
}

export function test_writer(mutable t: &testing::T) {
    let mutable data: [byte; 8192] = ([byte; 8192])::zero()
    {
        let mutable i = 0
        while i < data.length() {
            data[i] = (' ' + i % ('~' - ' ')) as byte
            i += 1
        }
    }
    let mutable w = &bytes::Buffer {}
    {
        let mutable i = 0
        while i < bufsizes.length() {
            {
                let mutable j = 0
                while j < bufsizes.length() {
                    let nwrite = bufsizes[i]
                    let bs = bufsizes[j]
                    w.reset()
                    let mutable buf = new_writer_size(w, bs)
                    let context = fmt::sprintf("nwrite=%d bufsize=%d", nwrite, bs)
                    let (n, e1) = buf.write(data[0..<nwrite])
                    if e1 != nil or n != nwrite {
                        t.common.errorf("%s: buf.Write %d = %d, %v", context, nwrite, n, e1)
                        j += 1
                        continue
                    }
                    {
                        let e = buf.flush()
                        if e != nil {
                            t.common.errorf("%s: buf.Flush = %v", context, e)
                        }
                    }
                    let written = w.bytes()
                    if written.length() != nwrite {
                        t.common.errorf("%s: %d bytes written", context, written.length())
                    }
                    {
                        let mutable l = 0
                        while l < written.length() {
                            if written[l] != data[l] {
                                t.common.errorf("wrong bytes written")
                                t.common.errorf("want=%q", data[..<written.length()])
                                t.common.errorf("have=%q", written)
                            }
                            l += 1
                        }
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
}

export function test_writer_append(mutable t: &testing::T) {
    let mutable got = &bytes::Buffer {}
    let mutable want: [byte] = nil
    let mutable rn = rand::new(rand::new_source(0))
    let mutable w = new_writer_size(got, 64)
    {
        let mutable i = 0
        while i < 100 {
            let mutable b = w.available_buffer()
            if w.available() != b.capacity() {
                t.common.fatalf("Available() = %v, want %v", w.available(), b.capacity())
            }
            if rn.intn(8) == 0 and b.capacity() > 0 {
                b = b[1..<1].with_max_capacity(b.capacity())
            }
            let n = rn.intn(1 << rn.intn(30)) as int64
            want = strconv::append_int(want, n, 10).appending(' ')
            b = strconv::append_int(b, n, 10).appending(' ')
            w.write(b)
            i += 1
        }
    }
    w.flush()
    if not bytes::equal(got.bytes(), want) {
        t.common.errorf("output mismatch:\ngot  %s\nwant %s", got.bytes(), want)
    }
}

struct ErrorWriterTest {
    n: integer,
    m: integer,
    err: Error,
    expect: Error,
}

export function (w: ErrorWriterTest).write(p: [byte]) -> (integer, Error) {
    return (p.length() * w.n / w.m, w.err)
}

let error_writer_tests: [ErrorWriterTest] = [
    ErrorWriterTest { n: 0, m: 1, err: nil, expect: io::err_short_write },
    ErrorWriterTest { n: 1, m: 2, err: nil, expect: io::err_short_write },
    ErrorWriterTest { n: 1, m: 1, err: nil, expect: nil },
    ErrorWriterTest { n: 0, m: 1, err: io::err_closed_pipe, expect: io::err_closed_pipe },
    ErrorWriterTest { n: 1, m: 2, err: io::err_closed_pipe, expect: io::err_closed_pipe },
    ErrorWriterTest { n: 1, m: 1, err: io::err_closed_pipe, expect: io::err_closed_pipe }
]

export function test_write_errors(mutable t: &testing::T) {
    for w in error_writer_tests {
        let mutable buf = new_writer(w)
        let (_, mutable e) = buf.write("hello world" as [byte])
        if e != nil {
            t.common.errorf("Write hello to %v: %v", w, e)
            continue
        }
        {
            let mutable i = 0
            while i < 2 {
                e = buf.flush()
                if e != w.expect {
                    t.common.errorf("Flush %d/2 %v: got %v, wanted %v", i + 1, w, e, w.expect)
                }
                i += 1
            }
        }
    }
}

export function test_new_reader_size_idempotent(mutable t: &testing::T) {
    const BUF_SIZE = 1000
    let b = new_reader_size(strings::new_reader("hello world"), BUF_SIZE)
    let b1 = new_reader_size(b, BUF_SIZE)
    if b1 != b {
        t.common.error("NewReaderSize did not detect underlying Reader")
    }
    let b2 = new_reader_size(b, 2 * BUF_SIZE)
    if b2 == b {
        t.common.error("NewReaderSize did not enlarge buffer")
    }
}

export function test_new_writer_size_idempotent(mutable t: &testing::T) {
    const BUF_SIZE = 1000
    let b = new_writer_size(&bytes::Buffer {}, BUF_SIZE)
    let b1 = new_writer_size(b, BUF_SIZE)
    if b1 != b {
        t.common.error("NewWriterSize did not detect underlying Writer")
    }
    let b2 = new_writer_size(b, 2 * BUF_SIZE)
    if b2 == b {
        t.common.error("NewWriterSize did not enlarge buffer")
    }
}

export function test_write_string(mutable t: &testing::T) {
    const BUF_SIZE = 8
    let mutable buf = &strings::Builder {}
    let mutable b = new_writer_size(buf, BUF_SIZE)
    b.write_string("0")
    b.write_string("123456")
    b.write_string("7890")
    b.write_string("abcdefghijklmnopqrstuvwxy")
    b.write_string("z")
    {
        let err = b.flush()
        if err != nil {
            t.common.error("WriteString", err)
        }
    }
    let s = "01234567890abcdefghijklmnopqrstuvwxyz"
    if buf.string() != s {
        t.common.errorf("WriteString wants %q gets %q", s, buf.string())
    }
}

export function test_write_string_string_writer(t: &testing::T) {
    const BUF_SIZE = 8
    {
        let mutable tw = &Teststringwriter {}
        let mutable b = new_writer_size(tw, BUF_SIZE)
        b.write_string("1234")
        tw.check(t, "", "")
        b.write_string("56789012")
        tw.check(t, "12345678", "")
        b.flush()
        tw.check(t, "123456789012", "")
    }
    {
        let mutable tw = &Teststringwriter {}
        let mutable b = new_writer_size(tw, BUF_SIZE)
        b.write_string("123456789")
        tw.check(t, "", "123456789")
    }
    {
        let mutable tw = &Teststringwriter {}
        let mutable b = new_writer_size(tw, BUF_SIZE)
        b.write_string("abc")
        tw.check(t, "", "")
        b.write_string("123456789012345")
        tw.check(t, "abc12345", "6789012345")
    }
    {
        let mutable tw = &Teststringwriter {}
        let mutable b = new_writer_size(tw, BUF_SIZE)
        b.write("abc" as [byte])
        tw.check(t, "", "")
        b.write_string("123456789012345")
        tw.check(t, "abc12345", "6789012345")
    }
}

struct Teststringwriter {
    write_field: string,
    write_string_field: string,
}

export function (mutable w: &Teststringwriter).write(b: [byte]) -> (integer, Error) {
    w.write_field += b as string
    return (b.length(), nil)
}

export function (mutable w: &Teststringwriter).write_string(s: string) -> (integer, Error) {
    w.write_string_field += s
    return (s.length(), nil)
}

function (w: &Teststringwriter).check(mutable t: &testing::T, write: string, write_string: string) {
    t.common.helper()
    if w.write_field != write {
        t.common.errorf("write: expected %q, got %q", write, w.write_field)
    }
    if w.write_string_field != write_string {
        t.common.errorf("writeString: expected %q, got %q", write_string, w.write_string_field)
    }
}

export function test_buffer_full(mutable t: &testing::T) {
    const LONG_STRING = "And now, hello, world! It is the time for all good men to come to the aid of their party"
    let mutable buf = new_reader_size(strings::new_reader(LONG_STRING), MIN_READ_BUFFER_SIZE)
    let (mutable line, mutable err) = buf.read_slice('!')
    if line as string != "And now, hello, " or err != err_buffer_full {
        t.common.errorf("first ReadSlice(,) = %q, %v", line, err)
    }
    (line, err) = buf.read_slice('!')
    if line as string != "world!" or err != nil {
        t.common.errorf("second ReadSlice(,) = %q, %v", line, err)
    }
}

export function test_peek(mutable t: &testing::T) {
    let p = ([byte])::with_length(10)
    let mutable buf = new_reader_size(strings::new_reader("abcdefghijklmnop"), MIN_READ_BUFFER_SIZE)
    {
        let (s, err) = buf.peek(1)
        if s as string != "a" or err != nil {
            t.common.fatalf("want %q got %q, err=%v", "a", s as string, err)
        }
    }
    {
        let (s, err) = buf.peek(4)
        if s as string != "abcd" or err != nil {
            t.common.fatalf("want %q got %q, err=%v", "abcd", s as string, err)
        }
    }
    {
        let (_, err) = buf.peek(-1)
        if err != err_negative_count {
            t.common.fatalf("want ErrNegativeCount got %v", err)
        }
    }
    {
        let (s, err) = buf.peek(32)
        if s as string != "abcdefghijklmnop" or err != err_buffer_full {
            t.common.fatalf("want %q, ErrBufFull got %q, err=%v", "abcdefghijklmnop", s as string, err)
        }
    }
    {
        let (_, err) = buf.read(p[0..<3])
        if p[0..<3] as string != "abc" or err != nil {
            t.common.fatalf("want %q got %q, err=%v", "abc", p[0..<3] as string, err)
        }
    }
    {
        let (s, err) = buf.peek(1)
        if s as string != "d" or err != nil {
            t.common.fatalf("want %q got %q, err=%v", "d", s as string, err)
        }
    }
    {
        let (s, err) = buf.peek(2)
        if s as string != "de" or err != nil {
            t.common.fatalf("want %q got %q, err=%v", "de", s as string, err)
        }
    }
    {
        let (_, err) = buf.read(p[0..<3])
        if p[0..<3] as string != "def" or err != nil {
            t.common.fatalf("want %q got %q, err=%v", "def", p[0..<3] as string, err)
        }
    }
    {
        let (s, err) = buf.peek(4)
        if s as string != "ghij" or err != nil {
            t.common.fatalf("want %q got %q, err=%v", "ghij", s as string, err)
        }
    }
    {
        let (_, err) = buf.read(p[0..])
        if p[0..] as string != "ghijklmnop" or err != nil {
            t.common.fatalf("want %q got %q, err=%v", "ghijklmnop", p[0..<MIN_READ_BUFFER_SIZE] as string, err)
        }
    }
    {
        let (s, err) = buf.peek(0)
        if s as string != "" or err != nil {
            t.common.fatalf("want %q got %q, err=%v", "", s as string, err)
        }
    }
    {
        let (_, err) = buf.peek(1)
        if err != io::eof {
            t.common.fatalf("want EOF got %v", err)
        }
    }
    buf = new_reader_size("abcd" as DataAndEOFReader, 32)
    {
        let (s, err) = buf.peek(2)
        if s as string != "ab" or err != nil {
            t.common.errorf("Peek(2) on \"abcd\", EOF = %q, %v; want \"ab\", nil", s as string, err)
        }
    }
    {
        let (s, err) = buf.peek(4)
        if s as string != "abcd" or err != nil {
            t.common.errorf("Peek(4) on \"abcd\", EOF = %q, %v; want \"abcd\", nil", s as string, err)
        }
    }
    {
        let (n, err) = buf.read(p[0..<5])
        if p[0..<n] as string != "abcd" or err != nil {
            t.common.fatalf("Read after peek = %q, %v; want abcd, EOF", p[0..<n], err)
        }
    }
    {
        let (n, err) = buf.read(p[0..<1])
        if p[0..<n] as string != "" or err != io::eof {
            t.common.fatalf("second Read after peek = %q, %v; want \"\", EOF", p[0..<n], err)
        }
    }
}

type DataAndEOFReader = string

export function (r: DataAndEOFReader).read(p: [byte]) -> (integer, Error) {
    return (p.copy_from(r), io::eof)
}

export function test_peek_then_unread_rune(t: &testing::T) {
    let mutable r = new_reader(strings::new_reader("x"))
    r.read_rune()
    r.peek(1)
    r.unread_rune()
    r.read_rune()
}

let test_output = "0123456789abcdefghijklmnopqrstuvwxy" as [byte]

let test_input = "012\n345\n678\n9ab\ncde\nfgh\nijk\nlmn\nopq\nrst\nuvw\nxy" as [byte]

let test_inputrn = "012\r\n345\r\n678\r\n9ab\r\ncde\r\nfgh\r\nijk\r\nlmn\r\nopq\r\nrst\r\nuvw\r\nxy\r\n\n\r\n" as [byte]

// TestReader wraps a [byte] and returns reads of a specific length.
struct TestReader {
    data: [byte],
    stride: integer,
}

export function (mutable t: &TestReader).read(buf: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    n = t.stride
    if n > t.data.length() {
        n = t.data.length()
    }
    if n > buf.length() {
        n = buf.length()
    }
    buf.copy_from(t.data)
    t.data = t.data[n..]
    if t.data.length() == 0 {
        err = io::eof
    }
    return (n, err)
}

function test_read_line_inner(mutable t: &testing::T, input: [byte]) {
    {
        let mutable stride = 1
        while stride < 2 {
            let mutable done = 0
            let mutable reader = TestReader { data: input, stride: stride }
            let mutable l = new_reader_size(&reader, input.length() + 1)
            loop {
                let (line, is_prefix, err) = l.read_line()
                if line.length() > 0 and err != nil {
                    t.common.errorf("ReadLine returned both data and error: %s", err)
                }
                if is_prefix {
                    t.common.errorf("ReadLine returned prefix")
                }
                if err != nil {
                    if err != io::eof {
                        t.common.fatalf("Got unknown error: %s", err)
                    }
                    break
                }
                {
                    let want = test_output[done..<done + line.length()]
                    if not bytes::equal(want, line) {
                        t.common.errorf("Bad line at stride %d: want: %x got: %x", stride, want, line)
                    }
                }
                done += line.length()
            }
            if done != test_output.length() {
                t.common.errorf("ReadLine didn't return everything: got: %d, want: %d (stride: %d)", done, test_output.length(), stride)
            }
            stride += 1
        }
    }
}

export function test_read_line(t: &testing::T) {
    test_read_line_inner(t, test_input)
    test_read_line_inner(t, test_inputrn)
}

export function test_line_too_long(mutable t: &testing::T) {
    let mutable data = ([byte])::with_length(0)
    {
        let mutable i = 0
        while i < MIN_READ_BUFFER_SIZE * 5 / 2 {
            data = data.appending('0' + ((i % 10) as byte))
            i += 1
        }
    }
    let buf = bytes::new_reader(data)
    let mutable l = new_reader_size(buf, MIN_READ_BUFFER_SIZE)
    let (mutable line, mutable is_prefix, mutable err) = l.read_line()
    if not is_prefix or not bytes::equal(line, data[..<MIN_READ_BUFFER_SIZE]) or err != nil {
        t.common.errorf("bad result for first line: got %q want %q %v", line, data[..<MIN_READ_BUFFER_SIZE], err)
    }
    data = data[line.length()..]
    (line, is_prefix, err) = l.read_line()
    if not is_prefix or not bytes::equal(line, data[..<MIN_READ_BUFFER_SIZE]) or err != nil {
        t.common.errorf("bad result for second line: got %q want %q %v", line, data[..<MIN_READ_BUFFER_SIZE], err)
    }
    data = data[line.length()..]
    (line, is_prefix, err) = l.read_line()
    if is_prefix or not bytes::equal(line, data[..<MIN_READ_BUFFER_SIZE / 2]) or err != nil {
        t.common.errorf("bad result for third line: got %q want %q %v", line, data[..<MIN_READ_BUFFER_SIZE / 2], err)
    }
    (line, is_prefix, err) = l.read_line()
    if is_prefix or err == nil {
        t.common.errorf("expected no more lines: %x %s", line, err)
    }
}

export function test_read_after_lines(mutable t: &testing::T) {
    let line1 = "this is line1"
    let rest_data = "this is line2\nthis is line 3\n"
    let inbuf = bytes::new_reader((line1 + "\n" + rest_data) as [byte])
    let mutable outbuf = &strings::Builder {}
    let max_line_length = line1.length() + rest_data.length() / 2
    let mutable l = new_reader_size(inbuf, max_line_length)
    let (line, is_prefix, mutable err) = l.read_line()
    if is_prefix or err != nil or line as string != line1 {
        t.common.errorf("bad result for first line: isPrefix=%v err=%v line=%q", is_prefix, err, line as string)
    }
    let mutable n: int64 = 0
    (n, err) = io::copy(outbuf, l)
    if n as integer != rest_data.length() or err != nil {
        t.common.errorf("bad result for Read: n=%d err=%v", n, err)
    }
    if outbuf.string() != rest_data {
        t.common.errorf("bad result for Read: got %q; expected %q", outbuf.string(), rest_data)
    }
}

export function test_read_empty_buffer(mutable t: &testing::T) {
    let mutable l = new_reader_size(&bytes::Buffer {}, MIN_READ_BUFFER_SIZE)
    let (line, is_prefix, err) = l.read_line()
    if err != io::eof {
        t.common.errorf("expected EOF from ReadLine, got '%s' %t %s", line, is_prefix, err)
    }
}

export function test_lines_after_read(mutable t: &testing::T) {
    let mutable l = new_reader_size(bytes::new_reader("foo" as [byte]), MIN_READ_BUFFER_SIZE)
    let (_, mutable err) = io::read_all(l)
    if err != nil {
        t.common.error(err)
        return
    }
    let mutable line: [byte] = nil
    let mutable is_prefix: boolean = false
    (line, is_prefix, err) = l.read_line()
    if err != io::eof {
        t.common.errorf("expected EOF from ReadLine, got '%s' %t %s", line, is_prefix, err)
    }
}

export function test_read_line_non_nil_line_or_error(mutable t: &testing::T) {
    let mutable r = new_reader(strings::new_reader("line 1\n"))
    {
        let mutable i = 0
        while i < 2 {
            let (l, _, err) = r.read_line()
            if l != nil and err != nil {
                t.common.fatalf("on line %d/2; ReadLine=%#v, %v; want non-nil line or Error, but not both", i + 1, l, err)
            }
            i += 1
        }
    }
}

struct ReadLineResult {
    line: [byte],
    is_prefix: boolean,
    err: Error,
}

let read_line_newlines_tests: [struct { input: string, expect: [ReadLineResult] }] = [struct { input: string, expect: [ReadLineResult] } { input: "012345678901234\r\n012345678901234\r\n", expect: [
    ReadLineResult { line: "012345678901234" as [byte], is_prefix: true, err: nil },
    ReadLineResult { line: nil, is_prefix: false, err: nil },
    ReadLineResult { line: "012345678901234" as [byte], is_prefix: true, err: nil },
    ReadLineResult { line: nil, is_prefix: false, err: nil },
    ReadLineResult { line: nil, is_prefix: false, err: io::eof }
] }, struct { input: string, expect: [ReadLineResult] } { input: "0123456789012345\r012345678901234\r", expect: [ReadLineResult { line: "0123456789012345" as [byte], is_prefix: true, err: nil }, ReadLineResult { line: "\r012345678901234" as [byte], is_prefix: true, err: nil }, ReadLineResult { line: "\r" as [byte], is_prefix: false, err: nil }, ReadLineResult { line: nil, is_prefix: false, err: io::eof }] }]

export function test_read_line_newlines(t: &testing::T) {
    for e in read_line_newlines_tests {
        test_read_line_newlines_inner(t, e.input, e.expect)
    }
}

function test_read_line_newlines_inner(mutable t: &testing::T, input: string, expect: [ReadLineResult]) {
    let mutable b = new_reader_size(strings::new_reader(input), MIN_READ_BUFFER_SIZE)
    for (i, e) in expect {
        let (line, is_prefix, err) = b.read_line()
        if not bytes::equal(line, e.line) {
            t.common.errorf("%q call %d, line == %q, want %q", input, i, line, e.line)
            return
        }
        if is_prefix != e.is_prefix {
            t.common.errorf("%q call %d, isPrefix == %v, want %v", input, i, is_prefix, e.is_prefix)
            return
        }
        if err != e.err {
            t.common.errorf("%q call %d, err == %v, want %v", input, i, err, e.err)
            return
        }
    }
}

function create_test_input(n: integer) -> [byte] {
    let mutable input = ([byte])::with_length(n)
    for i in 0..<input.length() {
        input[i] = (i % 251) as byte
        if i % 101 == 0 {
            input[i] ^= (i / 101) as byte
        }
    }
    return input
}

export function test_reader_write_to(mutable t: &testing::T) {
    let input = create_test_input(8192)
    let mutable r = new_reader(OnlyReader { reader: bytes::new_reader(input) })
    let mutable w = &bytes::Buffer {}
    {
        let (n, err) = r.write_to(w)
        if err != nil or n != input.length() as int64 {
            t.common.fatalf("r.WriteTo(w) = %d, %v, want %d, nil", n, err, input.length())
        }
    }
    for (i, val) in w.bytes() {
        if val != input[i] {
            t.common.errorf("after write: out[%d] = %#x, want %#x", i, val, input[i])
        }
    }
}

struct ErrorWriterToTest {
    rn: integer,
    wn: integer,
    rerr: Error,
    werr: Error,
    expected: Error,
}

export function (r: ErrorWriterToTest).read(p: [byte]) -> (integer, Error) {
    return (p.length() * r.rn, r.rerr)
}

export function (w: ErrorWriterToTest).write(p: [byte]) -> (integer, Error) {
    return (p.length() * w.wn, w.werr)
}

let error_writer_to_tests: [ErrorWriterToTest] = [ErrorWriterToTest { rn: 1, wn: 0, rerr: nil, werr: io::err_closed_pipe, expected: io::err_closed_pipe }, ErrorWriterToTest { rn: 0, wn: 1, rerr: io::err_closed_pipe, werr: nil, expected: io::err_closed_pipe }, ErrorWriterToTest {
    rn: 0,
    wn: 0,
    rerr: io::err_unexpected_eof,
    werr: io::err_closed_pipe,
    expected: io::err_unexpected_eof,
}, ErrorWriterToTest { rn: 0, wn: 1, rerr: io::eof, werr: nil, expected: nil }]

export function test_reader_write_to_errors(mutable t: &testing::T) {
    for (i, rw) in error_writer_to_tests {
        let mutable r = new_reader(rw)
        {
            let (_, err) = r.write_to(rw)
            if err != rw.expected {
                t.common.errorf("r.WriteTo(errorWriterToTests[%d]) = _, %v, want _,%v", i, err, rw.expected)
            }
        }
    }
}

export function test_writer_read_from(mutable t: &testing::T) {
    let ws: [(io::Writer) -> io::Writer] = [function(w: io::Writer) -> io::Writer {
        return OnlyWriter { writer: w }
    }, function(w: io::Writer) -> io::Writer {
        return w
    }]
    let rs: [(io::Reader) -> io::Reader] = [iotest::data_err_reader, function(r: io::Reader) -> io::Reader {
        return r
    }]
    for (ri, rfunc) in rs {
        for (wi, wfunc) in ws {
            let input = create_test_input(8192)
            let mutable b = &strings::Builder {}
            let mutable w = new_writer(wfunc(b))
            let r = rfunc(bytes::new_reader(input))
            {
                let (n, err) = w.read_from(r)
                if err != nil or n != input.length() as int64 {
                    t.common.errorf("ws[%d],rs[%d]: w.ReadFrom(r) = %d, %v, want %d, nil", wi, ri, n, err, input.length())
                    continue
                }
            }
            {
                let err = w.flush()
                if err != nil {
                    t.common.errorf("Flush returned %v", err)
                    continue
                }
            }
            {
                let got = b.string()
                let want = input as string
                if got != want {
                    t.common.errorf("ws[%d], rs[%d]:\ngot  %q\nwant %q\n", wi, ri, got, want)
                }
            }
        }
    }
}

struct ErrorReaderFromTest {
    rn: integer,
    wn: integer,
    rerr: Error,
    werr: Error,
    expected: Error,
}

export function (r: ErrorReaderFromTest).read(p: [byte]) -> (integer, Error) {
    return (p.length() * r.rn, r.rerr)
}

export function (w: ErrorReaderFromTest).write(p: [byte]) -> (integer, Error) {
    return (p.length() * w.wn, w.werr)
}

let error_reader_from_tests: [ErrorReaderFromTest] = [ErrorReaderFromTest { rn: 0, wn: 1, rerr: io::eof, werr: nil, expected: nil }, ErrorReaderFromTest { rn: 1, wn: 1, rerr: io::eof, werr: nil, expected: nil }, ErrorReaderFromTest { rn: 0, wn: 1, rerr: io::err_closed_pipe, werr: nil, expected: io::err_closed_pipe }, ErrorReaderFromTest {
    rn: 0,
    wn: 0,
    rerr: io::err_closed_pipe,
    werr: io::err_short_write,
    expected: io::err_closed_pipe,
}, ErrorReaderFromTest { rn: 1, wn: 0, rerr: nil, werr: io::err_short_write, expected: io::err_short_write }]

export function test_writer_read_from_errors(mutable t: &testing::T) {
    for (i, rw) in error_reader_from_tests {
        let mutable w = new_writer(rw)
        {
            let (_, err) = w.read_from(rw)
            if err != rw.expected {
                t.common.errorf("w.ReadFrom(errorReaderFromTests[%d]) = _, %v, want _,%v", i, err, rw.expected)
            }
        }
    }
}

// test_writer_read_from_counts tests that using io.Copy to copy into a
// bufio.Writer does not prematurely flush the buffer. For example, when
// buffering writes to a network socket, excessive network writes should be
// avoided.
export function test_writer_read_from_counts(mutable t: &testing::T) {
    let mutable w0: WriteCountingDiscard = 0
    let mutable b0 = new_writer_size(&w0, 1234)
    b0.write_string(strings::repeat("x", 1000))
    if w0 != 0 {
        t.common.fatalf("write 1000 'x's: got %d writes, want 0", w0)
    }
    b0.write_string(strings::repeat("x", 200))
    if w0 != 0 {
        t.common.fatalf("write 1200 'x's: got %d writes, want 0", w0)
    }
    io::copy(b0, OnlyReader { reader: strings::new_reader(strings::repeat("x", 30)) })
    if w0 != 0 {
        t.common.fatalf("write 1230 'x's: got %d writes, want 0", w0)
    }
    io::copy(b0, OnlyReader { reader: strings::new_reader(strings::repeat("x", 9)) })
    if w0 != 1 {
        t.common.fatalf("write 1239 'x's: got %d writes, want 1", w0)
    }
    let mutable w1: WriteCountingDiscard = 0
    let mutable b1 = new_writer_size(&w1, 1234)
    b1.write_string(strings::repeat("x", 1200))
    b1.flush()
    if w1 != 1 {
        t.common.fatalf("flush 1200 'x's: got %d writes, want 1", w1)
    }
    b1.write_string(strings::repeat("x", 89))
    if w1 != 1 {
        t.common.fatalf("write 1200 + 89 'x's: got %d writes, want 1", w1)
    }
    io::copy(b1, OnlyReader { reader: strings::new_reader(strings::repeat("x", 700)) })
    if w1 != 1 {
        t.common.fatalf("write 1200 + 789 'x's: got %d writes, want 1", w1)
    }
    io::copy(b1, OnlyReader { reader: strings::new_reader(strings::repeat("x", 600)) })
    if w1 != 2 {
        t.common.fatalf("write 1200 + 1389 'x's: got %d writes, want 2", w1)
    }
    b1.flush()
    if w1 != 3 {
        t.common.fatalf("flush 1200 + 1389 'x's: got %d writes, want 3", w1)
    }
}

// A writeCountingDiscard is like io.Discard and counts the number of times
// Write is called on it.
type WriteCountingDiscard = integer

export function (mutable w: &WriteCountingDiscard).write(p: [byte]) -> (integer, Error) {
    *w += 1
    return (p.length(), nil)
}

type NegativeReader = integer

export function (r: &NegativeReader).read(_: [byte]) -> (integer, Error) {
    return (-1, nil)
}

export function test_negative_read(mutable t: &testing::T) {
    let mutable b = new_reader(&NegativeReader::zero())
    defer function() {
        when recover() is {
            nil => {
                t.common.fatal("read did not panic")
            }
            Error as err => {
                if not strings::contains(err.error(), "reader returned negative count from Read") {
                    t.common.fatalf("wrong panic: %v", err)
                }
            }
            _ => {
                t.common.fatalf("unexpected panic value: %T(%v)", err, err)
            }
        }
    }()
    b.read(([byte])::with_length(100))
}

let err_fake = errors::new("fake error")

struct ErrorThenGoodReader {
    did_err: boolean,
    nread: integer,
}

export function (mutable r: &ErrorThenGoodReader).read(p: [byte]) -> (integer, Error) {
    r.nread += 1
    if not r.did_err {
        r.did_err = true
        return (0, err_fake)
    }
    return (p.length(), nil)
}

export function test_reader_clear_error(mutable t: &testing::T) {
    let r = &ErrorThenGoodReader {}
    let mutable b = new_reader(r)
    let buf = ([byte])::with_length(1)
    {
        let (_, err) = b.read(nil)
        if err != nil {
            t.common.fatalf("1st nil Read = %v; want nil", err)
        }
    }
    {
        let (_, err) = b.read(buf)
        if err != err_fake {
            t.common.fatalf("1st Read = %v; want errFake", err)
        }
    }
    {
        let (_, err) = b.read(nil)
        if err != nil {
            t.common.fatalf("2nd nil Read = %v; want nil", err)
        }
    }
    {
        let (_, err) = b.read(buf)
        if err != nil {
            t.common.fatalf("3rd Read with buffer = %v; want nil", err)
        }
    }
    if r.nread != 2 {
        t.common.errorf("num reads = %d; want 2", r.nread)
    }
}

// Test for golang.org/issue/5947
export function test_writer_read_from_while_full(mutable t: &testing::T) {
    let buf = &bytes::Buffer {}
    let mutable w = new_writer_size(buf, 10)
    let (n, mutable err) = w.write("0123456789" as [byte])
    if n != 10 or err != nil {
        t.common.fatalf("Write returned (%v, %v), want (10, nil)", n, err)
    }
    let mutable n2: int64 = 0
    (n2, err) = w.read_from(strings::new_reader("abcdef"))
    if n2 != 6 or err != nil {
        t.common.fatalf("ReadFrom returned (%v, %v), want (6, nil)", n2, err)
    }
}

struct EmptyThenNonEmptyReader {
    r: io::Reader,
    n: integer,
}

export function (mutable r: &EmptyThenNonEmptyReader).read(p: [byte]) -> (integer, Error) {
    if r.n <= 0 {
        return r.r.read(p)
    }
    r.n -= 1
    return (0, nil)
}

// Test for golang.org/issue/7611
export function test_writer_read_from_until_eof(mutable t: &testing::T) {
    let mutable buf = &bytes::Buffer {}
    let mutable w = new_writer_size(buf, 5)
    let (n, mutable err) = w.write("0123" as [byte])
    if n != 4 or err != nil {
        t.common.fatalf("Write returned (%v, %v), want (4, nil)", n, err)
    }
    let r = &EmptyThenNonEmptyReader { r: strings::new_reader("abcd"), n: 3 }
    let mutable n2: int64 = 0
    (n2, err) = w.read_from(r)
    if n2 != 4 or err != nil {
        t.common.fatalf("ReadFrom returned (%v, %v), want (4, nil)", n2, err)
    }
    w.flush()
    {
        let got = buf.string()
        let want = "0123abcd"
        if got != want {
            t.common.fatalf("buf.Bytes() returned %q, want %q", got, want)
        }
    }
}

export function test_writer_read_from_err_no_progress(mutable t: &testing::T) {
    let buf = &bytes::Buffer {}
    let mutable w = new_writer_size(buf, 5)
    let (n, mutable err) = w.write("0123" as [byte])
    if n != 4 or err != nil {
        t.common.fatalf("Write returned (%v, %v), want (4, nil)", n, err)
    }
    let r = &EmptyThenNonEmptyReader { r: strings::new_reader("abcd"), n: 100 }
    let mutable n2: int64 = 0
    (n2, err) = w.read_from(r)
    if n2 != 0 or err != io::err_no_progress {
        t.common.fatalf("buf.Bytes() returned (%v, %v), want (0, io.ErrNoProgress)", n2, err)
    }
}

struct ReadFromWriter {
    buf: [byte],
    write_bytes: integer,
    read_from_bytes: integer,
}

export function (mutable w: &ReadFromWriter).write(p: [byte]) -> (integer, Error) {
    w.buf = w.buf.extend(p)
    w.write_bytes += p.length()
    return (p.length(), nil)
}

export function (mutable w: &ReadFromWriter).read_from(r: io::Reader) -> (int64, Error) {
    let (b, err) = io::read_all(r)
    w.buf = w.buf.extend(b)
    w.read_from_bytes += b.length()
    return (b.length() as int64, err)
}

// Test that calling (*Writer).ReadFrom with a partially-filled buffer
// fills the buffer before switching over to ReadFrom.
export function test_writer_read_from_with_buffered_data(mutable t: &testing::T) {
    const BUFSIZE = 16
    let input = create_test_input(64)
    let rfw = &ReadFromWriter {}
    let mutable w = new_writer_size(rfw, BUFSIZE)
    const WRITE_SIZE = 8
    {
        let (n, err) = w.write(input[..<WRITE_SIZE])
        if n != WRITE_SIZE or err != nil {
            t.common.errorf("w.Write(%v bytes) = %v, %v; want %v, nil", WRITE_SIZE, n, err, WRITE_SIZE)
        }
    }
    let (n, err) = w.read_from(bytes::new_reader(input[WRITE_SIZE..]))
    {
        let wantn = input[WRITE_SIZE..].length()
        if n as integer != wantn or err != nil {
            t.common.errorf("io.Copy(w, %v bytes) = %v, %v; want %v, nil", wantn, n, err, wantn)
        }
    }
    {
        let err = w.flush()
        if err != nil {
            t.common.errorf("w.Flush() = %v, want nil", err)
        }
    }
    {
        let got = rfw.write_bytes
        let want = BUFSIZE
        if got != want {
            t.common.errorf("wrote %v bytes with Write, want %v", got, want)
        }
    }
    {
        let got = rfw.read_from_bytes
        let want = input.length() - BUFSIZE
        if got != want {
            t.common.errorf("wrote %v bytes with ReadFrom, want %v", got, want)
        }
    }
}

export function test_read_zero(mutable t: &testing::T) {
    for size in [100, 2] {
        t.run(fmt::sprintf("bufsize=%d", size), function(mutable t: &testing::T) {
            let r = io::multi_reader(strings::new_reader("abc"), &EmptyThenNonEmptyReader { r: strings::new_reader("def"), n: 1 })
            let mutable br = new_reader_size(r, size)
            let want = function(s: string, want_err: Error) {
                let p = ([byte])::with_length(50)
                let (n, err) = br.read(p)
                if err != want_err or n != s.length() or p[..<n] as string != s {
                    t.common.fatalf("read(%d) = %q, %v, want %q, %v", p.length(), p[..<n] as string, err, s, want_err)
                }
                t.common.logf("read(%d) = %q, %v", p.length(), p[..<n] as string, err)
            }
            want("abc", nil)
            want("", nil)
            want("def", nil)
            want("", io::eof)
        })
    }
}

export function test_reader_reset(mutable t: &testing::T) {
    let check_all = function(r: &Reader, want: string) {
        t.common.helper()
        let (all, err) = io::read_all(r)
        if err != nil {
            t.common.fatal(err)
        }
        if all as string != want {
            t.common.errorf("ReadAll returned %q, want %q", all, want)
        }
    }
    let mutable r = new_reader(strings::new_reader("foo foo"))
    let buf = ([byte])::with_length(3)
    r.read(buf)
    if buf as string != "foo" {
        t.common.errorf("buf = %q; want foo", buf)
    }
    r.reset(strings::new_reader("bar bar"))
    check_all(r, "bar bar")
    *r = Reader {}
    r.reset(strings::new_reader("bar bar"))
    check_all(r, "bar bar")
    r.reset(strings::new_reader("recur"))
    let mutable r2 = new_reader(r)
    check_all(r2, "recur")
    r.reset(strings::new_reader("recur2"))
    r2.reset(r)
    check_all(r2, "recur2")
}

export function test_writer_reset(mutable t: &testing::T) {
    let mutable buf1 = strings::Builder {}
    let mutable buf2 = strings::Builder {}
    let mutable buf3 = strings::Builder {}
    let mutable buf4 = strings::Builder {}
    let mutable buf5 = strings::Builder {}
    let mutable w = new_writer(&buf1)
    w.write_string("foo")
    w.reset(&buf2)
    w.write_string("bar")
    w.flush()
    if buf1.string() != "" {
        t.common.errorf("buf1 = %q; want empty", buf1.string())
    }
    if buf2.string() != "bar" {
        t.common.errorf("buf2 = %q; want bar", buf2.string())
    }
    *w = Writer {}
    w.reset(&buf3)
    w.write_string("bar")
    w.flush()
    if buf1.string() != "" {
        t.common.errorf("buf1 = %q; want empty", buf1.string())
    }
    if buf3.string() != "bar" {
        t.common.errorf("buf3 = %q; want bar", buf3.string())
    }
    w.reset(&buf4)
    let mutable w2 = new_writer(w)
    w2.write_string("recur")
    w2.flush()
    if buf4.string() != "recur" {
        t.common.errorf("buf4 = %q, want %q", buf4.string(), "recur")
    }
    w.reset(&buf5)
    w2.reset(w)
    w2.write_string("recur2")
    w2.flush()
    if buf5.string() != "recur2" {
        t.common.errorf("buf5 = %q, want %q", buf5.string(), "recur2")
    }
}

export function test_reader_discard(mutable t: &testing::T) {
    let tests: [struct { name: string, r: io::Reader, buf_size: integer, peek_size: integer, n: integer, want: integer, want_err: Error, want_buffered: integer }] = [struct { name: string, r: io::Reader, buf_size: integer, peek_size: integer, n: integer, want: integer, want_err: Error, want_buffered: integer } {
        name: "normal case",
        r: strings::new_reader("abcdefghijklmnopqrstuvwxyz"),
        peek_size: 16,
        n: 6,
        want: 6,
        want_buffered: 10,
    }, struct { name: string, r: io::Reader, buf_size: integer, peek_size: integer, n: integer, want: integer, want_err: Error, want_buffered: integer } {
        name: "discard causing read",
        r: strings::new_reader("abcdefghijklmnopqrstuvwxyz"),
        n: 6,
        want: 6,
        want_buffered: 10,
    }, struct { name: string, r: io::Reader, buf_size: integer, peek_size: integer, n: integer, want: integer, want_err: Error, want_buffered: integer } {
        name: "discard all without peek",
        r: strings::new_reader("abcdefghijklmnopqrstuvwxyz"),
        n: 26,
        want: 26,
        want_buffered: 0,
    }, struct { name: string, r: io::Reader, buf_size: integer, peek_size: integer, n: integer, want: integer, want_err: Error, want_buffered: integer } {
        name: "discard more than end",
        r: strings::new_reader("abcdefghijklmnopqrstuvwxyz"),
        n: 27,
        want: 26,
        want_err: io::eof,
        want_buffered: 0,
    }, struct { name: string, r: io::Reader, buf_size: integer, peek_size: integer, n: integer, want: integer, want_err: Error, want_buffered: integer } {
        name: "fill error, discard less",
        r: new_scripted_reader(function(p: [byte]) -> (integer, Error) {
            if p.length() < 5 {
                panic("unexpected small read")
            }
            return (5, errors::new("5-then-error"))
        }),
        n: 4,
        want: 4,
        want_err: nil,
        want_buffered: 1,
    }, struct { name: string, r: io::Reader, buf_size: integer, peek_size: integer, n: integer, want: integer, want_err: Error, want_buffered: integer } {
        name: "fill error, discard equal",
        r: new_scripted_reader(function(p: [byte]) -> (integer, Error) {
            if p.length() < 5 {
                panic("unexpected small read")
            }
            return (5, errors::new("5-then-error"))
        }),
        n: 5,
        want: 5,
        want_err: nil,
        want_buffered: 0,
    }, struct { name: string, r: io::Reader, buf_size: integer, peek_size: integer, n: integer, want: integer, want_err: Error, want_buffered: integer } {
        name: "fill error, discard more",
        r: new_scripted_reader(function(p: [byte]) -> (integer, Error) {
            if p.length() < 5 {
                panic("unexpected small read")
            }
            return (5, errors::new("5-then-error"))
        }),
        n: 6,
        want: 5,
        want_err: errors::new("5-then-error"),
        want_buffered: 0,
    }, struct { name: string, r: io::Reader, buf_size: integer, peek_size: integer, n: integer, want: integer, want_err: Error, want_buffered: integer } {
        name: "discard zero",
        r: new_scripted_reader(),
        n: 0,
        want: 0,
        want_err: nil,
        want_buffered: 0,
    }, struct { name: string, r: io::Reader, buf_size: integer, peek_size: integer, n: integer, want: integer, want_err: Error, want_buffered: integer } {
        name: "discard negative",
        r: new_scripted_reader(),
        n: -1,
        want: 0,
        want_err: err_negative_count,
        want_buffered: 0,
    }]
    for tt in tests {
        let mutable br = new_reader_size(tt.r, tt.buf_size)
        if tt.peek_size > 0 {
            let (peek_buf, err) = br.peek(tt.peek_size)
            if err != nil {
                t.common.errorf("%s: Peek(%d): %v", tt.name, tt.peek_size, err)
                continue
            }
            if peek_buf.length() != tt.peek_size {
                t.common.errorf("%s: len(Peek(%d)) = %v; want %v", tt.name, tt.peek_size, peek_buf.length(), tt.peek_size)
                continue
            }
        }
        let (discarded, err) = br.discard(tt.n)
        {
            let ge = fmt::sprint(err)
            let we = fmt::sprint(tt.want_err)
            if discarded != tt.want or ge != we {
                t.common.errorf("%s: Discard(%d) = (%v, %v); want (%v, %v)", tt.name, tt.n, discarded, ge, tt.want, we)
                continue
            }
        }
        {
            let bn = br.buffered()
            if bn != tt.want_buffered {
                t.common.errorf("%s: after Discard, Buffered = %d; want %d", tt.name, bn, tt.want_buffered)
            }
        }
    }
}

export function test_reader_size(mutable t: &testing::T) {
    {
        let got = new_reader(nil).size()
        let want = default_buf_size
        if got != want {
            t.common.errorf("NewReader's Reader.Size = %d; want %d", got, want)
        }
    }
    {
        let got = new_reader_size(nil, 1234).size()
        let want = 1234
        if got != want {
            t.common.errorf("NewReaderSize's Reader.Size = %d; want %d", got, want)
        }
    }
}

export function test_writer_size(mutable t: &testing::T) {
    {
        let got = new_writer(nil).size()
        let want = default_buf_size
        if got != want {
            t.common.errorf("NewWriter's Writer.Size = %d; want %d", got, want)
        }
    }
    {
        let got = new_writer_size(nil, 1234).size()
        let want = 1234
        if got != want {
            t.common.errorf("NewWriterSize's Writer.Size = %d; want %d", got, want)
        }
    }
}

// An onlyReader only implements io.Reader, no matter what other methods the underlying implementation may have.
struct OnlyReader {
    export reader: io::Reader,
}

export function (self_recv: OnlyReader).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

// An onlyWriter only implements io.Writer, no matter what other methods the underlying implementation may have.
struct OnlyWriter {
    export writer: io::Writer,
}

export function (self_recv: OnlyWriter).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

// A scriptedReader is an io.Reader that executes its steps sequentially.
type ScriptedReader = [([byte]) -> (integer, Error)]

export function (mutable sr: &ScriptedReader).read(p: [byte]) -> (integer, Error) {
    if (*sr).length() == 0 {
        panic("too many Read calls on scripted Reader. No steps remain.")
    }
    let step = (*sr)[0]
    *sr = (*sr)[1..]
    return step(p)
}

function new_scripted_reader(steps: [([byte]) -> (integer, Error)]...) -> io::Reader {
    let mutable sr = steps as ScriptedReader
    return &sr
}

// EofReader returns the number of bytes read and io.EOF for the read that consumes the last of the content.
struct EofReader {
    buf: [byte],
}

export function (mutable r: &EofReader).read(p: [byte]) -> (integer, Error) {
    let read = p.copy_from(r.buf)
    r.buf = r.buf[read..]
    when read is {
        0 | r.buf.length() => {
            return (read, io::eof)
        }
    }
    return (read, nil)
}

export function test_partial_read_eof(mutable t: &testing::T) {
    let src = ([byte])::with_length(10)
    let eof_r = &EofReader { buf: src }
    let mutable r = new_reader(eof_r)
    let dest = ([byte])::with_length(5)
    let (mutable read, mutable err) = r.read(dest)
    if err != nil {
        t.common.fatalf("unexpected error: %v", err)
    }
    {
        let n = dest.length()
        if read != n {
            t.common.fatalf("read %d bytes; wanted %d bytes", read, n)
        }
    }
    {
        let n = eof_r.buf.length()
        if n != 0 {
            t.common.fatalf("got %d bytes left in bufio.Reader source; want 0 bytes", n)
        }
    }
    {
        let n = r.buffered()
        if n != 5 {
            t.common.fatalf("got %d bytes buffered in bufio.Reader; want 5 bytes", n)
        }
    }
    (read, err) = r.read([])
    if err != nil {
        t.common.fatalf("unexpected error: %v", err)
    }
    if read != 0 {
        t.common.fatalf("read %d bytes; want 0 bytes", read)
    }
}

struct WriterWithReadFromError {}

export function (w: WriterWithReadFromError).read_from(r: io::Reader) -> (int64, Error) {
    return (0, errors::new("writerWithReadFromError error"))
}

export function (w: WriterWithReadFromError).write(b: [byte]) -> (integer, Error) {
    return (10, nil)
}

export function test_writer_read_from_must_set_underlying_error(mutable t: &testing::T) {
    let mutable wr = new_writer(WriterWithReadFromError {})
    {
        let (_, err) = wr.read_from(strings::new_reader("test2"))
        if err == nil {
            t.common.fatal("expected ReadFrom returns error, got nil")
        }
    }
    {
        let (_, err) = wr.write("123" as [byte])
        if err == nil {
            t.common.fatal("expected Write returns error, got nil")
        }
    }
}

struct WriteErrorOnlyWriter {}

export function (w: WriteErrorOnlyWriter).write(p: [byte]) -> (integer, Error) {
    return (0, errors::new("writeErrorOnlyWriter error"))
}

// Ensure that previous Write errors are immediately returned
// on any ReadFrom. See golang.org/issue/35194.
export function test_writer_read_from_must_return_underlying_error(mutable t: &testing::T) {
    let mutable wr = new_writer(WriteErrorOnlyWriter {})
    let s = "test1"
    let want_buffered = s.length()
    {
        let (_, err) = wr.write_string(s)
        if err != nil {
            t.common.fatalf("unexpected error: %v", err)
        }
    }
    {
        let err = wr.flush()
        if err == nil {
            t.common.error("expected flush error, got nil")
        }
    }
    {
        let (_, err) = wr.read_from(strings::new_reader("test2"))
        if err == nil {
            t.common.fatal("expected error, got nil")
        }
    }
    {
        let buffered = wr.buffered()
        if buffered != want_buffered {
            t.common.fatalf("Buffered = %v; want %v", buffered, want_buffered)
        }
    }
}

export function benchmark_reader_copy_optimal(b: &testing::B) {
    let mutable src_buf = bytes::new_buffer(([byte])::with_length(8192))
    let mutable src = new_reader(src_buf)
    let mutable dst_buf = &bytes::Buffer {}
    let dst = OnlyWriter { writer: dst_buf }
    {
        let mutable i = 0
        while i < b.n {
            src_buf.reset()
            src.reset(src_buf)
            dst_buf.reset()
            io::copy(dst, src)
            i += 1
        }
    }
}

export function benchmark_reader_copy_unoptimal(b: &testing::B) {
    let mutable src_buf = bytes::new_buffer(([byte])::with_length(8192))
    let mutable src = new_reader(OnlyReader { reader: src_buf })
    let mutable dst_buf = &bytes::Buffer {}
    let dst = OnlyWriter { writer: dst_buf }
    {
        let mutable i = 0
        while i < b.n {
            src_buf.reset()
            src.reset(OnlyReader { reader: src_buf })
            dst_buf.reset()
            io::copy(dst, src)
            i += 1
        }
    }
}

export function benchmark_reader_copy_no_write_to(b: &testing::B) {
    let mutable src_buf = bytes::new_buffer(([byte])::with_length(8192))
    let mutable src_reader = new_reader(src_buf)
    let src = OnlyReader { reader: src_reader }
    let mutable dst_buf = &bytes::Buffer {}
    let dst = OnlyWriter { writer: dst_buf }
    {
        let mutable i = 0
        while i < b.n {
            src_buf.reset()
            src_reader.reset(src_buf)
            dst_buf.reset()
            io::copy(dst, src)
            i += 1
        }
    }
}

export function benchmark_reader_write_to_optimal(mutable b: &testing::B) {
    const BUF_SIZE = 16 << 10
    let buf = ([byte])::with_length(BUF_SIZE)
    let mutable r = bytes::new_reader(buf)
    let mutable src_reader = new_reader_size(OnlyReader { reader: r }, 1 << 10)
    {
        let (_, ok) = try_as<io::ReaderFrom>(io::discard)
        if not ok {
            b.common.fatal("io.Discard doesn't support ReaderFrom")
        }
    }
    {
        let mutable i = 0
        while i < b.n {
            r.seek(0, io::SEEK_START)
            src_reader.reset(OnlyReader { reader: r })
            let (n, err) = src_reader.write_to(io::discard)
            if err != nil {
                b.common.fatal(err)
            }
            if n != BUF_SIZE {
                b.common.fatalf("n = %d; want %d", n, BUF_SIZE)
            }
            i += 1
        }
    }
}

export function benchmark_reader_read_string(mutable b: &testing::B) {
    let mutable r = strings::new_reader("       foo       foo        42        42        42        42        42        42        42        42       4.2       4.2       4.2       4.2\n")
    let mutable buf = new_reader(r)
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            r.seek(0, io::SEEK_START)
            buf.reset(r)
            let (_, err) = buf.read_string('\n')
            if err != nil {
                b.common.fatal(err)
            }
            i += 1
        }
    }
}

export function benchmark_writer_copy_optimal(b: &testing::B) {
    let mutable src_buf = bytes::new_buffer(([byte])::with_length(8192))
    let src = OnlyReader { reader: src_buf }
    let mutable dst_buf = &bytes::Buffer {}
    let mutable dst = new_writer(dst_buf)
    {
        let mutable i = 0
        while i < b.n {
            src_buf.reset()
            dst_buf.reset()
            dst.reset(dst_buf)
            io::copy(dst, src)
            i += 1
        }
    }
}

export function benchmark_writer_copy_unoptimal(b: &testing::B) {
    let mutable src_buf = bytes::new_buffer(([byte])::with_length(8192))
    let src = OnlyReader { reader: src_buf }
    let mutable dst_buf = &bytes::Buffer {}
    let mutable dst = new_writer(OnlyWriter { writer: dst_buf })
    {
        let mutable i = 0
        while i < b.n {
            src_buf.reset()
            dst_buf.reset()
            dst.reset(OnlyWriter { writer: dst_buf })
            io::copy(dst, src)
            i += 1
        }
    }
}

export function benchmark_writer_copy_no_read_from(b: &testing::B) {
    let mutable src_buf = bytes::new_buffer(([byte])::with_length(8192))
    let src = OnlyReader { reader: src_buf }
    let mutable dst_buf = &bytes::Buffer {}
    let mutable dst_writer = new_writer(dst_buf)
    let dst = OnlyWriter { writer: dst_writer }
    {
        let mutable i = 0
        while i < b.n {
            src_buf.reset()
            dst_buf.reset()
            dst_writer.reset(dst_buf)
            io::copy(dst, src)
            i += 1
        }
    }
}

export function benchmark_reader_empty(mutable b: &testing::B) {
    b.report_allocs()
    let str = strings::repeat("x", 16 << 10)
    {
        let mutable i = 0
        while i < b.n {
            let br = new_reader(strings::new_reader(str))
            let (n, err) = io::copy(io::discard, br)
            if err != nil {
                b.common.fatal(err)
            }
            if n != str.length() as int64 {
                b.common.fatal("wrong length")
            }
            i += 1
        }
    }
}

export function benchmark_writer_empty(mutable b: &testing::B) {
    b.report_allocs()
    let str = strings::repeat("x", 1 << 10)
    let bs = str as [byte]
    {
        let mutable i = 0
        while i < b.n {
            let mutable bw = new_writer(io::discard)
            bw.flush()
            bw.write_byte('a')
            bw.flush()
            bw.write_rune('B')
            bw.flush()
            bw.write(bs)
            bw.flush()
            bw.write_string(str)
            bw.flush()
            i += 1
        }
    }
}

export function benchmark_writer_flush(mutable b: &testing::B) {
    b.report_allocs()
    let mutable bw = new_writer(io::discard)
    let str = strings::repeat("x", 50)
    {
        let mutable i = 0
        while i < b.n {
            bw.write_string(str)
            bw.flush()
            i += 1
        }
    }
}

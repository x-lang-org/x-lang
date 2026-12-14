// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/textproto/writer_test.go
module textproto

import bufio
import strings
import testing

export function test_printf_line(mutable t: &testing::T) {
    let mutable buf = strings::Builder {}
    let mutable w = new_writer(bufio::new_writer(&buf))
    let err = w.printf_line("foo %d", 123)
    {
        let s = buf.string()
        if s != "foo 123\r\n" or err != nil {
            t.common.fatalf("s=%q; err=%s", s, err)
        }
    }
}

export function test_dot_writer(mutable t: &testing::T) {
    let mutable buf = strings::Builder {}
    let mutable w = new_writer(bufio::new_writer(&buf))
    let d = w.dot_writer()
    let (n, err) = d.write("abc\n.def\n..ghi\n.jkl\n." as [byte])
    if n != 21 or err != nil {
        t.common.fatalf("Write: %d, %s", n, err)
    }
    d.close()
    let want = "abc\r\n..def\r\n...ghi\r\n..jkl\r\n..\r\n.\r\n"
    {
        let s = buf.string()
        if s != want {
            t.common.fatalf("wrote %q", s)
        }
    }
}

export function test_dot_writer_close_empty_write(mutable t: &testing::T) {
    let mutable buf = strings::Builder {}
    let mutable w = new_writer(bufio::new_writer(&buf))
    let d = w.dot_writer()
    let (n, err) = d.write([])
    if n != 0 or err != nil {
        t.common.fatalf("Write: %d, %s", n, err)
    }
    d.close()
    let want = "\r\n.\r\n"
    {
        let s = buf.string()
        if s != want {
            t.common.fatalf("wrote %q; want %q", s, want)
        }
    }
}

export function test_dot_writer_close_no_write(mutable t: &testing::T) {
    let mutable buf = strings::Builder {}
    let mutable w = new_writer(bufio::new_writer(&buf))
    let d = w.dot_writer()
    d.close()
    let want = "\r\n.\r\n"
    {
        let s = buf.string()
        if s != want {
            t.common.fatalf("wrote %q; want %q", s, want)
        }
    }
}

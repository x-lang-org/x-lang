// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/io/example_test.go
module io_test

import fmt
import io
import log
import os
import strings

export function example_copy() {
    let r = strings::new_reader("some io.Reader stream to be read\n")
    {
        let (_, err) = io::copy(os::stdout, r)
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_copy_buffer() {
    let r1 = strings::new_reader("first reader\n")
    let r2 = strings::new_reader("second reader\n")
    let buf = ([byte])::with_length(8)
    {
        let (_, err) = io::copy_buffer(os::stdout, r1, buf)
        if err != nil {
            log::fatal(err)
        }
    }
    {
        let (_, err) = io::copy_buffer(os::stdout, r2, buf)
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_copy_n() {
    let r = strings::new_reader("some io.Reader stream to be read")
    {
        let (_, err) = io::copy_n(os::stdout, r, 4)
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_read_at_least() {
    let r = strings::new_reader("some io.Reader stream to be read\n")
    let buf = ([byte])::with_length(14)
    {
        let (_, err) = io::read_at_least(r, buf, 4)
        if err != nil {
            log::fatal(err)
        }
    }
    fmt::printf("%s\n", buf)
    let short_buf = ([byte])::with_length(3)
    {
        let (_, err) = io::read_at_least(r, short_buf, 4)
        if err != nil {
            fmt::println("error:", err)
        }
    }
    let long_buf = ([byte])::with_length(64)
    {
        let (_, err) = io::read_at_least(r, long_buf, 64)
        if err != nil {
            fmt::println("error:", err)
        }
    }
}

export function example_read_full() {
    let r = strings::new_reader("some io.Reader stream to be read\n")
    let buf = ([byte])::with_length(4)
    {
        let (_, err) = io::read_full(r, buf)
        if err != nil {
            log::fatal(err)
        }
    }
    fmt::printf("%s\n", buf)
    let long_buf = ([byte])::with_length(64)
    {
        let (_, err) = io::read_full(r, long_buf)
        if err != nil {
            fmt::println("error:", err)
        }
    }
}

export function example_write_string() {
    {
        let (_, err) = io::write_string(os::stdout, "Hello World")
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_limit_reader() {
    let r = strings::new_reader("some io.Reader stream to be read\n")
    let lr = io::limit_reader(r, 4)
    {
        let (_, err) = io::copy(os::stdout, lr)
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_multi_reader() {
    let r1 = strings::new_reader("first reader ")
    let r2 = strings::new_reader("second reader ")
    let r3 = strings::new_reader("third reader\n")
    let r = io::multi_reader(r1, r2, r3)
    {
        let (_, err) = io::copy(os::stdout, r)
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_tee_reader() {
    let mutable r: io::Reader = strings::new_reader("some io.Reader stream to be read\n")
    r = io::tee_reader(r, os::stdout)
    {
        let (_, err) = io::read_all(r)
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_section_reader() {
    let r = strings::new_reader("some io.Reader stream to be read\n")
    let s = io::new_section_reader(r, 5, 17)
    {
        let (_, err) = io::copy(os::stdout, s)
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_section_reader_read() {
    let r = strings::new_reader("some io.Reader stream to be read\n")
    let mutable s = io::new_section_reader(r, 5, 17)
    let buf = ([byte])::with_length(9)
    {
        let (_, err) = s.read(buf)
        if err != nil {
            log::fatal(err)
        }
    }
    fmt::printf("%s\n", buf)
}

export function example_section_reader_read_at() {
    let r = strings::new_reader("some io.Reader stream to be read\n")
    let mutable s = io::new_section_reader(r, 5, 17)
    let buf = ([byte])::with_length(6)
    {
        let (_, err) = s.read_at(buf, 10)
        if err != nil {
            log::fatal(err)
        }
    }
    fmt::printf("%s\n", buf)
}

export function example_section_reader_seek() {
    let r = strings::new_reader("some io.Reader stream to be read\n")
    let mutable s = io::new_section_reader(r, 5, 17)
    {
        let (_, err) = s.seek(10, io::SEEK_START)
        if err != nil {
            log::fatal(err)
        }
    }
    {
        let (_, err) = io::copy(os::stdout, s)
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_section_reader_size() {
    let r = strings::new_reader("some io.Reader stream to be read\n")
    let mutable s = io::new_section_reader(r, 5, 17)
    fmt::println(s.size())
}

export function example_seeker_seek() {
    let mutable r = strings::new_reader("some io.Reader stream to be read\n")
    r.seek(5, io::SEEK_START)
    {
        let (_, err) = io::copy(os::stdout, r)
        if err != nil {
            log::fatal(err)
        }
    }
    r.seek(-5, io::SEEK_END)
    {
        let (_, err) = io::copy(os::stdout, r)
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_multi_writer() {
    let r = strings::new_reader("some io.Reader stream to be read\n")
    let mutable buf1 = strings::Builder {}
    let mutable buf2 = strings::Builder {}
    let w = io::multi_writer(&buf1, &buf2)
    {
        let (_, err) = io::copy(w, r)
        if err != nil {
            log::fatal(err)
        }
    }
    fmt::print(buf1.string())
    fmt::print(buf2.string())
}

export function example_pipe() {
    let (r, mutable w) = io::pipe()
    concurrently { function() {
        fmt::fprint(w, "some io.Reader stream to be read\n")
        w.close()
    }() }
    {
        let (_, err) = io::copy(os::stdout, r)
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_read_all() {
    let r = strings::new_reader("Go is a general-purpose language designed with systems programming in mind.")
    let (b, err) = io::read_all(r)
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%s", b)
}

module std.bufio_test

import std.bufio
import std.bytes
import std.strings
import testing

export function test_bufio_reader_writer_scanner(t: &testing::T) {
    let mutable out = bytes::new_buffer(nil)
    let mutable w = bufio::new_writer(out)
    let mutable r = bufio::new_reader(strings::new_reader("first line\nsecond word\n"))
    let mutable rw = bufio::new_read_writer(r, w)

    let (line, err1) = rw.read_string('\n')
    if err1 != nil or line != "first line\n" {
        t.Errorf("read_string = %q, err=%v", line, err1)
    }

    let (_, err2) = rw.write_string("written!")
    let err3 = rw.flush()
    if err2 != nil or err3 != nil or out.string() != "written!" {
        t.Errorf("ReadWriter write/flush = %q, errs=%v/%v", out.string(), err2, err3)
    }

    let mutable sc = bufio::new_scanner(strings::new_reader("alpha beta gamma"))
    sc.split(bufio::scan_words)
    let mutable words = ([string])::with_length(0)
    while sc.scan() {
        words = words.appending(sc.text())
    }
    if sc.err() != nil or words.length() != 3 or words[0] != "alpha" or words[2] != "gamma" {
        t.Errorf("scanner words = %v, err=%v", words, sc.err())
    }
}

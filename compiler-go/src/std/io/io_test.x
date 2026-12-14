module std.io_test

import std.bytes
import std.io
import std.strings
import testing

export function test_io_helpers(t: &testing::T) {
    let r = strings::new_reader("hello io world")
    let lr = io::limit_reader(r, 8)
    let mut_buf = bytes::new_buffer(nil)
    let mut_tee = bytes::new_buffer(nil)
    let tr = io::tee_reader(lr, mut_tee)

    let (data, err) = io::read_all(tr)
    if err != nil or (data as string) != "hello io" or mut_tee.string() != "hello io" {
        t.Errorf("limit/tee/read_all failed: %q %q err=%v", data as string, mut_tee.string(), err)
    }

    let mr = io::multi_reader(strings::new_reader("one "), strings::new_reader("two"))
    let (_, err2) = io::copy(mut_buf, mr)
    if err2 != nil or mut_buf.string() != "one two" {
        t.Errorf("multi_reader/copy = %q err=%v", mut_buf.string(), err2)
    }

    let (mutable pr, mutable pw) = io::pipe()
    concurrently {
        (_, _) = io::write_string(pw, "piped")
        _ = pw.close()
    }
    let (pdata, perr) = io::read_all(pr)
    if perr != nil or (pdata as string) != "piped" {
        t.Errorf("pipe = %q err=%v", pdata as string, perr)
    }
}

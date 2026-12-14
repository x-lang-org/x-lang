// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/mime/multipart/example_test.go
module multipart_test

import fmt
import io
import log
import mime
import mime.multipart
import net.mail
import strings

export function example_new_reader() {
    let msg = &mail::Message { header: { "Content-Type": ["multipart/mixed; boundary=foo"] }, body: strings::new_reader("--foo\r\nFoo: one\r\n\r\nA section\r\n" + "--foo\r\nFoo: two\r\n\r\nAnd another\r\n" + "--foo--\r\n") }
    let (media_type, params, err) = mime::parse_media_type(msg.header.get("Content-Type"))
    if err != nil {
        log::fatal(err)
    }
    if strings::has_prefix(media_type, "multipart/") {
        let mutable mr = multipart::new_reader(msg.body, params["boundary"])
        loop {
            let (p, mutable err) = mr.next_part()
            if err == io::eof {
                return
            }
            if err != nil {
                log::fatal(err)
            }
            let mutable slurp: [byte] = nil
            (slurp, err) = io::read_all(p)
            if err != nil {
                log::fatal(err)
            }
            fmt::printf("Part %q: %q\n", p.header.get("Foo"), slurp)
        }
    }
}

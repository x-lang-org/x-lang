// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module httpresponse

import log
import net.http

function good_http_get() {
    let (mutable res, mutable err) = http::get("http://foo.com")
    if err != nil {
        log::fatal(err)
    }
    defer res.body.close()
}

function bad_http_get() {
    let (mutable res, mutable err) = http::get("http://foo.com")
    defer res.body.close()
    if err != nil {
        log::fatal(err)
    }
}

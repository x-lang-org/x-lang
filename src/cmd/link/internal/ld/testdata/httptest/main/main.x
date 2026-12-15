// A small test program that uses the net/http package. There is
// nothing special about net/http here, this is just a convenient way
// to pull in a lot of code.

module main

import net.http
import net.http.httptest

type StatusHandler = integer

export function (mutable h: &StatusHandler).serve_http(mutable w: http::ResponseWriter, mutable r: &http::Request) {
    w.write_header(((*h) as integer))
}

function main() {
    let mutable status = (http::STATUS_NOT_FOUND as StatusHandler)
    let mutable s = httptest::new_server(&status)
    defer s.close()
}

// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/mail/example_test.go
module mail_test

import fmt
import io
import log
import net.mail
import strings
import time

export function example_parse_address_list() {
    const LIST = "Alice <alice@example.com>, Bob <bob@example.com>, Eve <eve@example.com>"
    let (emails, err) = mail::parse_address_list(LIST)
    if err != nil {
        log::fatal(err)
    }
    for v in emails {
        fmt::println(v.name, v.address)
    }
}

export function example_parse_address() {
    let (e, err) = mail::parse_address("Alice <alice@example.com>")
    if err != nil {
        log::fatal(err)
    }
    fmt::println(e.name, e.address)
}

export function example_read_message() {
    let msg = "Date: Mon, 23 Jun 2015 11:40:36 -0400\nFrom: Gopher <from@example.com>\nTo: Another Gopher <to@example.com>\nSubject: Gophers at Gophercon\n\nMessage body\n"
    let r = strings::new_reader(msg)
    let (m, mutable err) = mail::read_message(r)
    if err != nil {
        log::fatal(err)
    }
    let header = m.header
    fmt::println("Date:", header.get("Date"))
    fmt::println("From:", header.get("From"))
    fmt::println("To:", header.get("To"))
    fmt::println("Subject:", header.get("Subject"))
    let mutable body: [byte] = nil
    (body, err) = io::read_all(m.body)
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%s", body)
}

export function example_parse_date() {
    let date_str = "Wed, 09 Oct 2024 09:55:06 -0700"
    let (t, err) = mail::parse_date(date_str)
    if err != nil {
        log::fatalf("Failed to parse date: %v", err)
    }
    fmt::println(t.format(time::RFC3339))
}

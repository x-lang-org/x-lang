// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/smtp/example_test.go
module smtp_test

import fmt
import log
import net.smtp
import io

export function example() {
    let (mutable c, mutable err) = smtp::dial("mail.example.com:25")
    if err != nil {
        log::fatal(err)
    }
    {
        let err = c.mail("sender@example.org")
        if err != nil {
            log::fatal(err)
        }
    }
    {
        let err = c.rcpt("recipient@example.net")
        if err != nil {
            log::fatal(err)
        }
    }
    let mutable wc: io::WriteCloser = nil
    (wc, err) = c.data()
    if err != nil {
        log::fatal(err)
    }
    (_, err) = fmt::fprintf(wc, "This is the email body")
    if err != nil {
        log::fatal(err)
    }
    err = wc.close()
    if err != nil {
        log::fatal(err)
    }
    err = c.quit()
    if err != nil {
        log::fatal(err)
    }
}

let from = "gopher@example.net"

let msg = "dummy message" as [byte]

let recipients = ["foo@example.com"]

export function example_plain_auth() {
    let hostname = "mail.example.com"
    let auth = smtp::plain_auth("", "user@example.com", "password", hostname)
    let err = smtp::send_mail(hostname + ":25", auth, from, recipients, msg)
    if err != nil {
        log::fatal(err)
    }
}

export function example_send_mail() {
    let auth = smtp::plain_auth("", "user@example.com", "password", "mail.example.com")
    let to = ["recipient@example.net"]
    let msg = ("To: recipient@example.net\r\n" + "Subject: discount Gophers!\r\n" + "\r\n" + "This is the email body.\r\n") as [byte]
    let err = smtp::send_mail("mail.example.com:25", auth, "sender@example.org", to, msg)
    if err != nil {
        log::fatal(err)
    }
}

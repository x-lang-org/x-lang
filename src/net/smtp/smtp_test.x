// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/smtp/smtp_test.go
module smtp

import bufio
import bytes
import crypto.tls
import crypto.x509
import fmt
import internal.testenv
import io
import net
import net.textproto
import runtime
import strings
import testing
import time

struct AuthTest {
    auth: Auth,
    challenges: [string],
    name: string,
    responses: [string],
}

let auth_tests: [AuthTest] = [AuthTest {
    auth: plain_auth("", "user", "pass", "testserver"),
    challenges: [],
    name: "PLAIN",
    responses: ["\x00user\x00pass"],
}, AuthTest {
    auth: plain_auth("foo", "bar", "baz", "testserver"),
    challenges: [],
    name: "PLAIN",
    responses: ["foo\x00bar\x00baz"],
}, AuthTest {
    auth: crammd5_auth("user", "pass"),
    challenges: ["<123456.1322876914@testserver>"],
    name: "CRAM-MD5",
    responses: ["", "user 287eb355114cf5c471c26a875f1ca4ae"],
}]

export function test_auth(mutable t: &testing::T) {
    label 'test_loop:
    for (i, test) in auth_tests {
        let (name, resp, err) = test.auth.start(&ServerInfo { name: "testserver", tls: true, auth: nil })
        if name != test.name {
            t.common.errorf("#%d got name %s, expected %s", i, name, test.name)
        }
        if not bytes::equal(resp, test.responses[0] as [byte]) {
            t.common.errorf("#%d got response %s, expected %s", i, resp, test.responses[0])
        }
        if err != nil {
            t.common.errorf("#%d error: %s", i, err)
        }
        for j in 0..<test.challenges.length() {
            let challenge = test.challenges[j] as [byte]
            let expected = test.responses[j + 1] as [byte]
            let (resp, err) = test.auth.next(challenge, true)
            if err != nil {
                t.common.errorf("#%d error: %s", i, err)
                continue 'test_loop
            }
            if not bytes::equal(resp, expected) {
                t.common.errorf("#%d got %s, expected %s", i, resp, expected)
                continue 'test_loop
            }
        }
    }
}

export function test_auth_plain(mutable t: &testing::T) {
    let tests: [struct { auth_name: string, server: &ServerInfo, err: string }] = [
        struct { auth_name: string, server: &ServerInfo, err: string } { auth_name: "servername", server: &ServerInfo { name: "servername", tls: true } },
        struct { auth_name: string, server: &ServerInfo, err: string } { auth_name: "localhost", server: &ServerInfo { name: "localhost", tls: false } },
        struct { auth_name: string, server: &ServerInfo, err: string } { auth_name: "servername", server: &ServerInfo { name: "servername", auth: ["PLAIN"] }, err: "unencrypted connection" },
        struct { auth_name: string, server: &ServerInfo, err: string } { auth_name: "servername", server: &ServerInfo { name: "servername", auth: ["CRAM-MD5"] }, err: "unencrypted connection" },
        struct { auth_name: string, server: &ServerInfo, err: string } { auth_name: "servername", server: &ServerInfo { name: "attacker", tls: true }, err: "wrong host name" }
    ]
    for (i, tt) in tests {
        let auth = plain_auth("foo", "bar", "baz", tt.auth_name)
        let (_, _, err) = auth.start(tt.server)
        let mutable got = ""
        if err != nil {
            got = err.error()
        }
        if got != tt.err {
            t.common.errorf("%d. got error = %q; want %q", i, got, tt.err)
        }
    }
}

// Issue 17794: don't send a trailing space on AUTH command when there's no password.
export function test_client_auth_trim_space(mutable t: &testing::T) {
    let server = "220 hello world\r\n" + "200 some more"
    let mutable wrote = strings::Builder {}
    let mutable fake = Faker {}
    fake.read_writer = struct { export reader: io::Reader, export writer: io::Writer } { reader: strings::new_reader(server), writer: &wrote }
    let (mutable c, err) = new_client(fake, "fake.host")
    if err != nil {
        t.common.fatalf("NewClient: %v", err)
    }
    c.tls = true
    c.did_hello = true
    c.auth(ToServerEmptyAuth {})
    c.close()
    {
        let got = wrote.string()
        let want = "AUTH FOOAUTH\r\n*\r\nQUIT\r\n"
        if got != want {
            t.common.errorf("wrote %q; want %q", got, want)
        }
    }
}

// ToServerEmptyAuth is an implementation of Auth that only implements
// the Start method, and returns "FOOAUTH", nil, nil. Notably, it returns
// zero bytes for "toServer" so we can test that we don't send spaces at
// the end of the line. See TestClientAuthTrimSpace.
struct ToServerEmptyAuth {}

export function (ToServerEmptyAuth).start(server: &ServerInfo) -> (string, [byte], Error) {
    return ("FOOAUTH", nil, nil)
}

export function (ToServerEmptyAuth).next(from_server: [byte], more: boolean) -> ([byte], Error) {
    panic("unexpected call")
}

struct Faker {
    export read_writer: io::ReadWriter,
}

export function (self_recv: Faker).read(p: [byte]) -> (integer, Error) {
    return self_recv.read_writer.read(p)
}

export function (self_recv: Faker).write(p: [byte]) -> (integer, Error) {
    return self_recv.read_writer.write(p)
}

export function (f: Faker).close() -> Error {
    return nil
}

export function (f: Faker).local_addr() -> net::Addr {
    return nil
}

export function (f: Faker).remote_addr() -> net::Addr {
    return nil
}

export function (f: Faker).set_deadline(_: time::Time) -> Error {
    return nil
}

export function (f: Faker).set_read_deadline(_: time::Time) -> Error {
    return nil
}

export function (f: Faker).set_write_deadline(_: time::Time) -> Error {
    return nil
}

export function test_basic(mutable t: &testing::T) {
    let server = strings::join(strings::split(basic_server, "\n"), "\r\n")
    let client = strings::join(strings::split(basic_client, "\n"), "\r\n")
    let mutable cmdbuf = strings::Builder {}
    let mutable bcmdbuf = bufio::new_writer(&cmdbuf)
    let mutable fake = Faker {}
    fake.read_writer = bufio::new_read_writer(bufio::new_reader(strings::new_reader(server)), bcmdbuf)
    let mutable c = &Client { text: textproto::new_conn(fake), local_name: "localhost" }
    {
        let err = c.helo()
        if err != nil {
            t.common.fatalf("HELO failed: %s", err)
        }
    }
    {
        let err = c.ehlo()
        if err == nil {
            t.common.fatalf("Expected first EHLO to fail")
        }
    }
    {
        let err = c.ehlo()
        if err != nil {
            t.common.fatalf("Second EHLO failed: %s", err)
        }
    }
    c.did_hello = true
    {
        let (ok, args) = c.extension("aUtH")
        if not ok or args != "LOGIN PLAIN" {
            t.common.fatalf("Expected AUTH supported")
        }
    }
    {
        let (ok, _) = c.extension("DSN")
        if ok {
            t.common.fatalf("Shouldn't support DSN")
        }
    }
    {
        let err = c.mail("user@gmail.com")
        if err == nil {
            t.common.fatalf("MAIL should require authentication")
        }
    }
    {
        let err = c.verify("user1@gmail.com")
        if err == nil {
            t.common.fatalf("First VRFY: expected no verification")
        }
    }
    {
        let err = c.verify("user2@gmail.com>\r\nDATA\r\nAnother injected message body\r\n.\r\nQUIT\r\n")
        if err == nil {
            t.common.fatalf("VRFY should have failed due to a message injection attempt")
        }
    }
    {
        let err = c.verify("user2@gmail.com")
        if err != nil {
            t.common.fatalf("Second VRFY: expected verification, got %s", err)
        }
    }
    c.tls = true
    c.server_name = "smtp.google.com"
    {
        let err = c.auth(plain_auth("", "user", "pass", "smtp.google.com"))
        if err != nil {
            t.common.fatalf("AUTH failed: %s", err)
        }
    }
    {
        let err = c.rcpt("golang-nuts@googlegroups.com>\r\nDATA\r\nInjected message body\r\n.\r\nQUIT\r\n")
        if err == nil {
            t.common.fatalf("RCPT should have failed due to a message injection attempt")
        }
    }
    {
        let err = c.mail("user@gmail.com>\r\nDATA\r\nAnother injected message body\r\n.\r\nQUIT\r\n")
        if err == nil {
            t.common.fatalf("MAIL should have failed due to a message injection attempt")
        }
    }
    {
        let err = c.mail("user@gmail.com")
        if err != nil {
            t.common.fatalf("MAIL failed: %s", err)
        }
    }
    {
        let err = c.rcpt("golang-nuts@googlegroups.com")
        if err != nil {
            t.common.fatalf("RCPT failed: %s", err)
        }
    }
    let msg = "From: user@gmail.com\nTo: golang-nuts@googlegroups.com\nSubject: Hooray for Go\n\nLine 1\n.Leading dot line .\nGoodbye."
    let (w, err) = c.data()
    if err != nil {
        t.common.fatalf("DATA failed: %s", err)
    }
    {
        let (_, err) = w.write(msg as [byte])
        if err != nil {
            t.common.fatalf("Data write failed: %s", err)
        }
    }
    {
        let err = w.close()
        if err != nil {
            t.common.fatalf("Bad data response: %s", err)
        }
    }
    {
        let err = c.quit()
        if err != nil {
            t.common.fatalf("QUIT failed: %s", err)
        }
    }
    bcmdbuf.flush()
    let actualcmds = cmdbuf.string()
    if client != actualcmds {
        t.common.fatalf("Got:\n%s\nExpected:\n%s", actualcmds, client)
    }
}

let basic_server = "250 mx.google.com at your service\n502 Unrecognized command.\n250-mx.google.com at your service\n250-SIZE 35651584\n250-AUTH LOGIN PLAIN\n250 8BITMIME\n530 Authentication required\n252 Send some mail, I'll try my best\n250 User is valid\n235 Accepted\n250 Sender OK\n250 Receiver OK\n354 Go ahead\n250 Data OK\n221 OK\n"

let basic_client = "HELO localhost\nEHLO localhost\nEHLO localhost\nMAIL FROM:<user@gmail.com> BODY=8BITMIME\nVRFY user1@gmail.com\nVRFY user2@gmail.com\nAUTH PLAIN AHVzZXIAcGFzcw==\nMAIL FROM:<user@gmail.com> BODY=8BITMIME\nRCPT TO:<golang-nuts@googlegroups.com>\nDATA\nFrom: user@gmail.com\nTo: golang-nuts@googlegroups.com\nSubject: Hooray for Go\n\nLine 1\n..Leading dot line .\nGoodbye.\n.\nQUIT\n"

export function test_helo_failed(mutable t: &testing::T) {
    let server_lines = "502 EH?\n502 EH?\n221 OK\n"
    let client_lines = "EHLO localhost\nHELO localhost\nQUIT\n"
    let server = strings::join(strings::split(server_lines, "\n"), "\r\n")
    let client = strings::join(strings::split(client_lines, "\n"), "\r\n")
    let mutable cmdbuf = strings::Builder {}
    let mutable bcmdbuf = bufio::new_writer(&cmdbuf)
    let mutable fake = Faker {}
    fake.read_writer = bufio::new_read_writer(bufio::new_reader(strings::new_reader(server)), bcmdbuf)
    let mutable c = &Client { text: textproto::new_conn(fake), local_name: "localhost" }
    {
        let err = c.hello("localhost")
        if err == nil {
            t.common.fatal("expected EHLO to fail")
        }
    }
    {
        let err = c.quit()
        if err != nil {
            t.common.errorf("QUIT failed: %s", err)
        }
    }
    bcmdbuf.flush()
    let actual = cmdbuf.string()
    if client != actual {
        t.common.errorf("Got:\n%s\nWant:\n%s", actual, client)
    }
}

export function test_extensions(mutable t: &testing::T) {
    let fake = function(mutable server: string) -> (&Client, &bufio::Writer, &strings::Builder) {
        let mutable c: &Client = nil
        let mutable bcmdbuf: &bufio::Writer = nil
        let mutable cmdbuf: &strings::Builder = nil
        server = strings::join(strings::split(server, "\n"), "\r\n")
        cmdbuf = &strings::Builder {}
        bcmdbuf = bufio::new_writer(cmdbuf)
        let mutable fake = Faker {}
        fake.read_writer = bufio::new_read_writer(bufio::new_reader(strings::new_reader(server)), bcmdbuf)
        c = &Client { text: textproto::new_conn(fake), local_name: "localhost" }
        return (c, bcmdbuf, cmdbuf)
    }
    t.run("helo", function(mutable t: &testing::T) {
        const BASIC_SERVER = "250 mx.google.com at your service\n250 Sender OK\n221 Goodbye\n"
        const BASIC_CLIENT = "HELO localhost\nMAIL FROM:<user@gmail.com>\nQUIT\n"
        let (mutable c, mutable bcmdbuf, mutable cmdbuf) = fake(BASIC_SERVER)
        {
            let err = c.helo()
            if err != nil {
                t.common.fatalf("HELO failed: %s", err)
            }
        }
        c.did_hello = true
        {
            let err = c.mail("user@gmail.com")
            if err != nil {
                t.common.fatalf("MAIL FROM failed: %s", err)
            }
        }
        {
            let err = c.quit()
            if err != nil {
                t.common.fatalf("QUIT failed: %s", err)
            }
        }
        bcmdbuf.flush()
        let actualcmds = cmdbuf.string()
        let client = strings::join(strings::split(BASIC_CLIENT, "\n"), "\r\n")
        if client != actualcmds {
            t.common.fatalf("Got:\n%s\nExpected:\n%s", actualcmds, client)
        }
    })
    t.run("ehlo", function(mutable t: &testing::T) {
        const BASIC_SERVER = "250-mx.google.com at your service\n250 SIZE 35651584\n250 Sender OK\n221 Goodbye\n"
        const BASIC_CLIENT = "EHLO localhost\nMAIL FROM:<user@gmail.com>\nQUIT\n"
        let (mutable c, mutable bcmdbuf, mutable cmdbuf) = fake(BASIC_SERVER)
        {
            let err = c.hello("localhost")
            if err != nil {
                t.common.fatalf("EHLO failed: %s", err)
            }
        }
        {
            let (ok, _) = c.extension("8BITMIME")
            if ok {
                t.common.fatalf("Shouldn't support 8BITMIME")
            }
        }
        {
            let (ok, _) = c.extension("SMTPUTF8")
            if ok {
                t.common.fatalf("Shouldn't support SMTPUTF8")
            }
        }
        {
            let err = c.mail("user@gmail.com")
            if err != nil {
                t.common.fatalf("MAIL FROM failed: %s", err)
            }
        }
        {
            let err = c.quit()
            if err != nil {
                t.common.fatalf("QUIT failed: %s", err)
            }
        }
        bcmdbuf.flush()
        let actualcmds = cmdbuf.string()
        let client = strings::join(strings::split(BASIC_CLIENT, "\n"), "\r\n")
        if client != actualcmds {
            t.common.fatalf("Got:\n%s\nExpected:\n%s", actualcmds, client)
        }
    })
    t.run("ehlo 8bitmime", function(mutable t: &testing::T) {
        const BASIC_SERVER = "250-mx.google.com at your service\n250-SIZE 35651584\n250 8BITMIME\n250 Sender OK\n221 Goodbye\n"
        const BASIC_CLIENT = "EHLO localhost\nMAIL FROM:<user@gmail.com> BODY=8BITMIME\nQUIT\n"
        let (mutable c, mutable bcmdbuf, mutable cmdbuf) = fake(BASIC_SERVER)
        {
            let err = c.hello("localhost")
            if err != nil {
                t.common.fatalf("EHLO failed: %s", err)
            }
        }
        {
            let (ok, _) = c.extension("8BITMIME")
            if not ok {
                t.common.fatalf("Should support 8BITMIME")
            }
        }
        {
            let (ok, _) = c.extension("SMTPUTF8")
            if ok {
                t.common.fatalf("Shouldn't support SMTPUTF8")
            }
        }
        {
            let err = c.mail("user@gmail.com")
            if err != nil {
                t.common.fatalf("MAIL FROM failed: %s", err)
            }
        }
        {
            let err = c.quit()
            if err != nil {
                t.common.fatalf("QUIT failed: %s", err)
            }
        }
        bcmdbuf.flush()
        let actualcmds = cmdbuf.string()
        let client = strings::join(strings::split(BASIC_CLIENT, "\n"), "\r\n")
        if client != actualcmds {
            t.common.fatalf("Got:\n%s\nExpected:\n%s", actualcmds, client)
        }
    })
    t.run("ehlo smtputf8", function(mutable t: &testing::T) {
        const BASIC_SERVER = "250-mx.google.com at your service\n250-SIZE 35651584\n250 SMTPUTF8\n250 Sender OK\n221 Goodbye\n"
        const BASIC_CLIENT = "EHLO localhost\nMAIL FROM:<user+📧@gmail.com> SMTPUTF8\nQUIT\n"
        let (mutable c, mutable bcmdbuf, mutable cmdbuf) = fake(BASIC_SERVER)
        {
            let err = c.hello("localhost")
            if err != nil {
                t.common.fatalf("EHLO failed: %s", err)
            }
        }
        {
            let (ok, _) = c.extension("8BITMIME")
            if ok {
                t.common.fatalf("Shouldn't support 8BITMIME")
            }
        }
        {
            let (ok, _) = c.extension("SMTPUTF8")
            if not ok {
                t.common.fatalf("Should support SMTPUTF8")
            }
        }
        {
            let err = c.mail("user+📧@gmail.com")
            if err != nil {
                t.common.fatalf("MAIL FROM failed: %s", err)
            }
        }
        {
            let err = c.quit()
            if err != nil {
                t.common.fatalf("QUIT failed: %s", err)
            }
        }
        bcmdbuf.flush()
        let actualcmds = cmdbuf.string()
        let client = strings::join(strings::split(BASIC_CLIENT, "\n"), "\r\n")
        if client != actualcmds {
            t.common.fatalf("Got:\n%s\nExpected:\n%s", actualcmds, client)
        }
    })
    t.run("ehlo 8bitmime smtputf8", function(mutable t: &testing::T) {
        const BASIC_SERVER = "250-mx.google.com at your service\n250-SIZE 35651584\n250-8BITMIME\n250 SMTPUTF8\n250 Sender OK\n221 Goodbye\n\t"
        const BASIC_CLIENT = "EHLO localhost\nMAIL FROM:<user+📧@gmail.com> BODY=8BITMIME SMTPUTF8\nQUIT\n"
        let (mutable c, mutable bcmdbuf, mutable cmdbuf) = fake(BASIC_SERVER)
        {
            let err = c.hello("localhost")
            if err != nil {
                t.common.fatalf("EHLO failed: %s", err)
            }
        }
        c.did_hello = true
        {
            let (ok, _) = c.extension("8BITMIME")
            if not ok {
                t.common.fatalf("Should support 8BITMIME")
            }
        }
        {
            let (ok, _) = c.extension("SMTPUTF8")
            if not ok {
                t.common.fatalf("Should support SMTPUTF8")
            }
        }
        {
            let err = c.mail("user+📧@gmail.com")
            if err != nil {
                t.common.fatalf("MAIL FROM failed: %s", err)
            }
        }
        {
            let err = c.quit()
            if err != nil {
                t.common.fatalf("QUIT failed: %s", err)
            }
        }
        bcmdbuf.flush()
        let actualcmds = cmdbuf.string()
        let client = strings::join(strings::split(BASIC_CLIENT, "\n"), "\r\n")
        if client != actualcmds {
            t.common.fatalf("Got:\n%s\nExpected:\n%s", actualcmds, client)
        }
    })
}

export function test_new_client(mutable t: &testing::T) {
    let server = strings::join(strings::split(new_client_server, "\n"), "\r\n")
    let client = strings::join(strings::split(new_client_client, "\n"), "\r\n")
    let mutable cmdbuf = strings::Builder {}
    let mutable bcmdbuf = bufio::new_writer(&cmdbuf)
    let out = function() -> string {
        bcmdbuf.flush()
        return cmdbuf.string()
    }
    let mutable fake = Faker {}
    fake.read_writer = bufio::new_read_writer(bufio::new_reader(strings::new_reader(server)), bcmdbuf)
    let (mutable c, err) = new_client(fake, "fake.host")
    if err != nil {
        t.common.fatalf("NewClient: %v\n(after %v)", err, out())
    }
    defer c.close()
    {
        let (ok, args) = c.extension("aUtH")
        if not ok or args != "LOGIN PLAIN" {
            t.common.fatalf("Expected AUTH supported")
        }
    }
    {
        let (ok, _) = c.extension("DSN")
        if ok {
            t.common.fatalf("Shouldn't support DSN")
        }
    }
    {
        let err = c.quit()
        if err != nil {
            t.common.fatalf("QUIT failed: %s", err)
        }
    }
    let actualcmds = out()
    if client != actualcmds {
        t.common.fatalf("Got:\n%s\nExpected:\n%s", actualcmds, client)
    }
}

let new_client_server = "220 hello world\n250-mx.google.com at your service\n250-SIZE 35651584\n250-AUTH LOGIN PLAIN\n250 8BITMIME\n221 OK\n"

let new_client_client = "EHLO localhost\nQUIT\n"

export function test_new_client2(mutable t: &testing::T) {
    let server = strings::join(strings::split(new_client2_server, "\n"), "\r\n")
    let client = strings::join(strings::split(new_client2_client, "\n"), "\r\n")
    let mutable cmdbuf = strings::Builder {}
    let mutable bcmdbuf = bufio::new_writer(&cmdbuf)
    let mutable fake = Faker {}
    fake.read_writer = bufio::new_read_writer(bufio::new_reader(strings::new_reader(server)), bcmdbuf)
    let (mutable c, err) = new_client(fake, "fake.host")
    if err != nil {
        t.common.fatalf("NewClient: %v", err)
    }
    defer c.close()
    {
        let (ok, _) = c.extension("DSN")
        if ok {
            t.common.fatalf("Shouldn't support DSN")
        }
    }
    {
        let err = c.quit()
        if err != nil {
            t.common.fatalf("QUIT failed: %s", err)
        }
    }
    bcmdbuf.flush()
    let actualcmds = cmdbuf.string()
    if client != actualcmds {
        t.common.fatalf("Got:\n%s\nExpected:\n%s", actualcmds, client)
    }
}

let new_client2_server = "220 hello world\n502 EH?\n250-mx.google.com at your service\n250-SIZE 35651584\n250-AUTH LOGIN PLAIN\n250 8BITMIME\n221 OK\n"

let new_client2_client = "EHLO localhost\nHELO localhost\nQUIT\n"

export function test_new_client_with_tls(mutable t: &testing::T) {
    let (cert, mutable err) = tls::x509_key_pair(localhost_cert, localhost_key)
    if err != nil {
        t.common.fatalf("loadcert: %v", err)
    }
    let mutable config = tls::Config { certificates: [cert] }
    let mutable ln: net::Listener = nil
    (ln, err) = tls::listen("tcp", "127.0.0.1:0", &config)
    if err != nil {
        (ln, err) = tls::listen("tcp", "[::1]:0", &config)
        if err != nil {
            t.common.fatalf("server: listen: %v", err)
        }
    }
    concurrently { function() {
        let (conn, mutable err) = ln.accept()
        if err != nil {
            t.common.errorf("server: accept: %v", err)
            return
        }
        defer conn.close()
        (_, err) = conn.write("220 SIGNS\r\n" as [byte])
        if err != nil {
            t.common.errorf("server: write: %v", err)
            return
        }
    }() }
    config.insecure_skip_verify = true
    let mutable conn: &tls::Conn = nil
    (conn, err) = tls::dial("tcp", ln.addr().string(), &config)
    if err != nil {
        t.common.fatalf("client: dial: %v", err)
    }
    defer conn.close()
    let mutable client: &Client = nil
    (client, err) = new_client(conn, ln.addr().string())
    if err != nil {
        t.common.fatalf("smtp: newclient: %v", err)
    }
    if not client.tls {
        t.common.errorf("client.tls Got: %t Expected: %t", client.tls, true)
    }
}

export function test_hello(mutable t: &testing::T) {
    if hello_server.length() != hello_client.length() {
        t.common.fatalf("Hello server and client size mismatch")
    }
    {
        let mutable i = 0
        while i < hello_server.length() {
            let server = strings::join(strings::split(base_hello_server + hello_server[i], "\n"), "\r\n")
            let client = strings::join(strings::split(base_hello_client + hello_client[i], "\n"), "\r\n")
            let mutable cmdbuf = strings::Builder {}
            let mutable bcmdbuf = bufio::new_writer(&cmdbuf)
            let mutable fake = Faker {}
            fake.read_writer = bufio::new_read_writer(bufio::new_reader(strings::new_reader(server)), bcmdbuf)
            let (mutable c, mutable err) = new_client(fake, "fake.host")
            if err != nil {
                t.common.fatalf("NewClient: %v", err)
            }
            defer c.close()
            c.local_name = "customhost"
            err = nil
            when i is {
                0 => {
                    err = c.hello("hostinjection>\n\rDATA\r\nInjected message body\r\n.\r\nQUIT\r\n")
                    if err == nil {
                        t.common.errorf("Expected Hello to be rejected due to a message injection attempt")
                    }
                    err = c.hello("customhost")
                }
                1 => {
                    err = c.start_tls(nil)
                    if err.error() == "502 \"Not implemented\"" {
                        err = nil
                    }
                }
                2 => {
                    err = c.verify("test@example.com")
                }
                3 => {
                    c.tls = true
                    c.server_name = "smtp.google.com"
                    err = c.auth(plain_auth("", "user", "pass", "smtp.google.com"))
                }
                4 => {
                    err = c.mail("test@example.com")
                }
                5 => {
                    let (ok, _) = c.extension("feature")
                    if ok {
                        t.common.errorf("Expected FEATURE not to be supported")
                    }
                }
                6 => {
                    err = c.reset()
                }
                7 => {
                    err = c.quit()
                }
                8 => {
                    err = c.verify("test@example.com")
                    if err != nil {
                        err = c.hello("customhost")
                        if err != nil {
                            t.common.errorf("Want error, got none")
                        }
                    }
                }
                9 => {
                    err = c.noop()
                }
                _ => {
                    t.common.fatalf("Unhandled command")
                }
            }
            if err != nil {
                t.common.errorf("Command %d failed: %v", i, err)
            }
            bcmdbuf.flush()
            let actualcmds = cmdbuf.string()
            if client != actualcmds {
                t.common.errorf("Got:\n%s\nExpected:\n%s", actualcmds, client)
            }
            i += 1
        }
    }
}

let base_hello_server = "220 hello world\n502 EH?\n250-mx.google.com at your service\n250 FEATURE\n"

let hello_server = [
    "", "502 Not implemented\n", "250 User is valid\n", "235 Accepted\n", "250 Sender ok\n",
    "", "250 Reset ok\n", "221 Goodbye\n", "250 Sender ok\n", "250 ok\n"
]

let base_hello_client = "EHLO customhost\nHELO customhost\n"

let hello_client = [
    "", "STARTTLS\n", "VRFY test@example.com\n", "AUTH PLAIN AHVzZXIAcGFzcw==\n",
    "MAIL FROM:<test@example.com>\n", "", "RSET\n", "QUIT\n", "VRFY test@example.com\n",
    "NOOP\n"
]

export function test_send_mail(mutable t: &testing::T) {
    let server = strings::join(strings::split(send_mail_server, "\n"), "\r\n")
    let client = strings::join(strings::split(send_mail_client, "\n"), "\r\n")
    let mutable cmdbuf = strings::Builder {}
    let mutable bcmdbuf = bufio::new_writer(&cmdbuf)
    let (l, mutable err) = net::listen("tcp", "127.0.0.1:0")
    if err != nil {
        t.common.fatalf("Unable to create listener: %v", err)
    }
    defer l.close()
    let done = Channel<struct {}>::new()
    concurrently { function(data: [string]) {
        defer done.close()
        let (conn, err) = l.accept()
        if err != nil {
            t.common.errorf("Accept error: %v", err)
            return
        }
        defer conn.close()
        let mutable tc = textproto::new_conn(conn)
        {
            let mutable i = 0
            while i < data.length() and data[i] != "" {
                tc.writer.printf_line("%s", data[i])
                while data[i].length() >= 4 and data[i][3] == '-' {
                    i += 1
                    tc.writer.printf_line("%s", data[i])
                }
                if data[i] == "221 Goodbye" {
                    return
                }
                let mutable read = false
                while not read or data[i] == "354 Go ahead" {
                    let (msg, err) = tc.reader.read_line()
                    bcmdbuf.write((msg + "\r\n") as [byte])
                    read = true
                    if err != nil {
                        t.common.errorf("Read error: %v", err)
                        return
                    }
                    if data[i] == "354 Go ahead" and msg == "." {
                        break
                    }
                }
                i += 1
            }
        }
    }(strings::split(server, "\r\n")) }
    err = send_mail(l.addr().string(), nil, "test@example.com", ["other@example.com>\n\rDATA\r\nInjected message body\r\n.\r\nQUIT\r\n"], strings::replace("From: test@example.com\nTo: other@example.com\nSubject: SendMail test\n\nSendMail is working for me.\n", "\n", "\r\n", -1) as [byte])
    if err == nil {
        t.common.errorf("Expected SendMail to be rejected due to a message injection attempt")
    }
    err = send_mail(l.addr().string(), nil, "test@example.com", ["other@example.com"], strings::replace("From: test@example.com\nTo: other@example.com\nSubject: SendMail test\n\nSendMail is working for me.\n", "\n", "\r\n", -1) as [byte])
    if err != nil {
        t.common.errorf("%v", err)
    }
    done.receive()
    bcmdbuf.flush()
    let actualcmds = cmdbuf.string()
    if client != actualcmds {
        t.common.errorf("Got:\n%s\nExpected:\n%s", actualcmds, client)
    }
}

let send_mail_server = "220 hello world\n502 EH?\n250 mx.google.com at your service\n250 Sender ok\n250 Receiver ok\n354 Go ahead\n250 Data ok\n221 Goodbye\n"

let send_mail_client = "EHLO localhost\nHELO localhost\nMAIL FROM:<test@example.com>\nRCPT TO:<other@example.com>\nDATA\nFrom: test@example.com\nTo: other@example.com\nSubject: SendMail test\n\nSendMail is working for me.\n.\nQUIT\n"

export function test_send_mail_with_auth(mutable t: &testing::T) {
    let (l, mutable err) = net::listen("tcp", "127.0.0.1:0")
    if err != nil {
        t.common.fatalf("Unable to create listener: %v", err)
    }
    defer l.close()
    let err_ch = Channel<Error>::new()
    concurrently { function() {
        defer err_ch.close()
        let (conn, mutable err) = l.accept()
        if err != nil {
            err_ch.send(fmt::errorf("Accept: %v", err))
            return
        }
        defer conn.close()
        let mutable tc = textproto::new_conn(conn)
        tc.writer.printf_line("220 hello world")
        let mutable msg: string = ""
        (msg, err) = tc.reader.read_line()
        if err != nil {
            err_ch.send(fmt::errorf("ReadLine error: %v", err))
            return
        }
        const WANT_MSG = "EHLO localhost"
        if msg != WANT_MSG {
            err_ch.send(fmt::errorf("unexpected response %q; want %q", msg, WANT_MSG))
            return
        }
        err = tc.writer.printf_line("250 mx.google.com at your service")
        if err != nil {
            err_ch.send(fmt::errorf("PrintfLine: %v", err))
            return
        }
    }() }
    err = send_mail(l.addr().string(), plain_auth("", "user", "pass", "smtp.google.com"), "test@example.com", ["other@example.com"], strings::replace("From: test@example.com\nTo: other@example.com\nSubject: SendMail test\n\nSendMail is working for me.\n", "\n", "\r\n", -1) as [byte])
    if err == nil {
        t.common.error("SendMail: Server doesn't support AUTH, expected to get an error, but got none ")
    }
    if err.error() != "smtp: server doesn't support AUTH" {
        t.common.errorf("Expected: smtp: server doesn't support AUTH, got: %s", err)
    }
    err = err_ch.receive()
    if err != nil {
        t.common.fatalf("server error: %v", err)
    }
}

export function test_auth_failed(mutable t: &testing::T) {
    let server = strings::join(strings::split(auth_failed_server, "\n"), "\r\n")
    let client = strings::join(strings::split(auth_failed_client, "\n"), "\r\n")
    let mutable cmdbuf = strings::Builder {}
    let mutable bcmdbuf = bufio::new_writer(&cmdbuf)
    let mutable fake = Faker {}
    fake.read_writer = bufio::new_read_writer(bufio::new_reader(strings::new_reader(server)), bcmdbuf)
    let (mutable c, mutable err) = new_client(fake, "fake.host")
    if err != nil {
        t.common.fatalf("NewClient: %v", err)
    }
    defer c.close()
    c.tls = true
    c.server_name = "smtp.google.com"
    err = c.auth(plain_auth("", "user", "pass", "smtp.google.com"))
    if err == nil {
        t.common.error("Auth: expected error; got none")
    } else if err.error() != "535 \"Invalid credentials\\nplease see www.example.com\"" {
        t.common.errorf("Auth: got error: %v, want: %s", err, "535 \"Invalid credentials\\nplease see www.example.com\"")
    }
    bcmdbuf.flush()
    let actualcmds = cmdbuf.string()
    if client != actualcmds {
        t.common.errorf("Got:\n%s\nExpected:\n%s", actualcmds, client)
    }
}

let auth_failed_server = "220 hello world\n250-mx.google.com at your service\n250 AUTH LOGIN PLAIN\n535-Invalid credentials\n535 please see www.example.com\n221 Goodbye\n"

let auth_failed_client = "EHLO localhost\nAUTH PLAIN AHVzZXIAcGFzcw==\n*\nQUIT\n"

export function test_tls_client(mutable t: &testing::T) {
    if runtime::GOOS == "freebsd" or runtime::GOOS == "js" or runtime::GOOS == "wasip1" {
        testenv::skip_flaky(t, 19229)
    }
    let ln = new_local_listener(t)
    defer ln.close()
    let errc = Channel<Error>::new()
    concurrently { function() {
        errc.send(send_mail_inner(ln.addr().string()))
    }() }
    let (conn, err) = ln.accept()
    if err != nil {
        t.common.fatalf("failed to accept connection: %v", err)
    }
    defer conn.close()
    {
        let err = server_handle(conn, t)
        if err != nil {
            t.common.fatalf("failed to handle connection: %v", err)
        }
    }
    {
        let err = errc.receive()
        if err != nil {
            t.common.fatalf("client error: %v", err)
        }
    }
}

export function test_tls_conn_state(mutable t: &testing::T) {
    let ln = new_local_listener(t)
    defer ln.close()
    let client_done = Channel<boolean>::new()
    let server_done = Channel<boolean>::new()
    concurrently { function() {
        defer server_done.close()
        let (c, err) = ln.accept()
        if err != nil {
            t.common.errorf("Server accept: %v", err)
            return
        }
        defer c.close()
        {
            let err = server_handle(c, t)
            if err != nil {
                t.common.errorf("server error: %v", err)
            }
        }
    }() }
    concurrently { function() {
        defer client_done.close()
        let (mutable c, err) = dial(ln.addr().string())
        if err != nil {
            t.common.errorf("Client dial: %v", err)
            return
        }
        defer c.quit()
        let cfg = &tls::Config { server_name: "example.com" }
        test_hook_start_tls(cfg)
        {
            let err = c.start_tls(cfg)
            if err != nil {
                t.common.errorf("StartTLS: %v", err)
                return
            }
        }
        let (cs, ok) = c.tls_connection_state()
        if not ok {
            t.common.errorf("TLSConnectionState returned ok == false; want true")
            return
        }
        if cs.version == 0 or not cs.handshake_complete {
            t.common.errorf("ConnectionState = %#v; expect non-zero Version and HandshakeComplete", cs)
        }
    }() }
    client_done.receive()
    server_done.receive()
}

function new_local_listener(mutable t: &testing::T) -> net::Listener {
    let (mutable ln, mutable err) = net::listen("tcp", "127.0.0.1:0")
    if err != nil {
        (ln, err) = net::listen("tcp6", "[::1]:0")
    }
    if err != nil {
        t.common.fatal(err)
    }
    return ln
}

struct SmtpSender {
    w: io::Writer,
}

function (s: SmtpSender).send(f: string) {
    s.w.write((f + "\r\n") as [byte])
}

// smtp server, finely tailored to deal with our own client only!
function server_handle(mutable c: net::Conn, mutable t: &testing::T) -> Error {
    let send = SmtpSender { w: c }.send
    send("220 127.0.0.1 ESMTP service ready")
    let mutable s = bufio::new_scanner(c)
    while s.scan() {
        when s.text() is {
            "EHLO localhost" => {
                send("250-127.0.0.1 ESMTP offers a warm hug of welcome")
                send("250-STARTTLS")
                send("250 Ok")
            }
            "STARTTLS" => {
                send("220 Go ahead")
                let (keypair, err) = tls::x509_key_pair(localhost_cert, localhost_key)
                if err != nil {
                    return err
                }
                let config = &tls::Config { certificates: [keypair] }
                c = tls::server(c, config)
                defer c.close()
                return server_handle_tls(c, t)
            }
            _ => {
                t.common.fatalf("unrecognized command: %q", s.text())
            }
        }
    }
    return s.err()
}

function server_handle_tls(c: net::Conn, mutable t: &testing::T) -> Error {
    let send = SmtpSender { w: c }.send
    let mutable s = bufio::new_scanner(c)
    while s.scan() {
        when s.text() is {
            "EHLO localhost" => {
                send("250 Ok")
            }
            "MAIL FROM:<joe1@example.com>" => {
                send("250 Ok")
            }
            "RCPT TO:<joe2@example.com>" => {
                send("250 Ok")
            }
            "DATA" => {
                send("354 send the mail data, end with .")
                send("250 Ok")
            }
            "Subject: test" => {
            }
            "" => {
            }
            "howdy!" => {
            }
            "." => {
            }
            "QUIT" => {
                send("221 127.0.0.1 Service closing transmission channel")
                return nil
            }
            _ => {
                t.common.fatalf("unrecognized command during TLS: %q", s.text())
            }
        }
    }
    return s.err()
}

function init() {
    let mutable test_root_c_as = x509::new_cert_pool()
    test_root_c_as.append_certs_from_pem(localhost_cert)
    test_hook_start_tls = function(mutable config: &tls::Config) {
        config.root_c_as = test_root_c_as
        config.time = function() -> time::Time {
            return time::unix(0, 0)
        }
    }
}

function send_mail_inner(host_port: string) -> Error {
    let from = "joe1@example.com"
    let to = ["joe2@example.com"]
    return send_mail(host_port, nil, from, to, "Subject: test\n\nhowdy!" as [byte])
}

// localhost_cert is a PEM-encoded TLS cert generated from src/crypto/tls:
// go run generate_cert.go --rsa-bits 2048 --host 127.0.0.1,::1,example.com \
// --ca --start-date "Jan 1 00:00:00 1970" --duration=1000000h
// The actual expiry time of this cert should not matter since we set
// tls.Config.Time to be fixed in our tests.
let localhost_cert = "\n-----BEGIN CERTIFICATE-----\nMIIDOjCCAiKgAwIBAgIRAM1/4MS0P4BXstjv50eeEsswDQYJKoZIhvcNAQELBQAw\nEjEQMA4GA1UEChMHQWNtZSBDbzAgFw03MDAxMDEwMDAwMDBaGA8yMDg0MDEyOTE2\nMDAwMFowEjEQMA4GA1UEChMHQWNtZSBDbzCCASIwDQYJKoZIhvcNAQEBBQADggEP\nADCCAQoCggEBAN5KVxPqz+h6hHC3QBg7ZwCZUql4Mbz7LvrYg+1CCRJnbWdK2MTP\ns0Hi3CKzAEE6H52rPO1kqdcIo2D1Pw2PC7/TB6w8ASLumJQaZfBlbaZesbBfrtIu\niEtSKs/Iwxp57mn9RbjUkQgu3nSzjrgbFPrktz6lJ4LfC6azN62klkCTfspCDTjU\nSk58dlygIweYkIiWHAh5f+KvKT1aeheNMkLEx1KZ+Vz+Y/oEnEKjRxBcnUIwzIrZ\n/fXbvRq8Fa9nLuDO8F0JDcM1Zg9gzPvFmdFy8fifC3H/uflcLVJp4ImtEWEoVPvt\nOQLAwkulknsXACBVsCu/JgDU7Yda6Lk2Qq0CAwEAAaOBiDCBhTAOBgNVHQ8BAf8E\nBAMCAqQwEwYDVR0lBAwwCgYIKwYBBQUHAwEwDwYDVR0TAQH/BAUwAwEB/zAdBgNV\nHQ4EFgQU3YcFHBnqY6c03/Ydoy94fa59+F8wLgYDVR0RBCcwJYILZXhhbXBsZS5j\nb22HBH8AAAGHEAAAAAAAAAAAAAAAAAAAAAEwDQYJKoZIhvcNAQELBQADggEBANI7\nDKO8ub7SOwesjcnt4fCfHumink2ixo2nxW/DpnNWBaAhA529HCAa7BgAFzQi/ES1\nALEFEr0Phad4KA+9qrQXIJsMV/GTPPsTVuluU9Uhq6V2M8YelQuoMDbnjZDWcdZV\n0arpMdVT8vU4eOE7XWlo83gA08+1mX4WbEI5XaHDeKE4ogifCGamroOTzJidfMg/\ntz01iclVt7Fkri6PYcUS+8ySYrc2XH+h1P2xZCNP8VhAsrpnqQqGS85TTSUkOgZt\nITQpEVnLIDwZSX0zYrN5z8gChVhzzMR8XmsOpMUBJL5qcpWrqy/ZswmsMvjVXmeN\nzQLoXduc3BgLtaXv7O0=\n-----END CERTIFICATE-----" as [byte]

// localhost_key is the private key for localhostCert.
let localhost_key = testing_key("\n-----BEGIN RSA TESTING KEY-----\nMIIEvgIBADANBgkqhkiG9w0BAQEFAASCBKgwggSkAgEAAoIBAQDeSlcT6s/oeoRw\nt0AYO2cAmVKpeDG8+y762IPtQgkSZ21nStjEz7NB4twiswBBOh+dqzztZKnXCKNg\n9T8Njwu/0wesPAEi7piUGmXwZW2mXrGwX67SLohLUirPyMMaee5p/UW41JEILt50\ns464GxT65Lc+pSeC3wumszetpJZAk37KQg041EpOfHZcoCMHmJCIlhwIeX/iryk9\nWnoXjTJCxMdSmflc/mP6BJxCo0cQXJ1CMMyK2f31270avBWvZy7gzvBdCQ3DNWYP\nYMz7xZnRcvH4nwtx/7n5XC1SaeCJrRFhKFT77TkCwMJLpZJ7FwAgVbArvyYA1O2H\nWui5NkKtAgMBAAECggEAG4ZS//lcYyoAikB2pEl+uJlDng5vAjqMF62FsHQz0V6T\nMm4XJ0+cn7TqkzVc+7apwYk5kx+a1DCSomfbtd8XklocIhyP+3ZV2EjohHrat/YT\nxIYkjIwMfl8fQ/lVB0s/1UnyPy+7AatkCklNi8h2sZZuhkhG+zKJK8wXQd4WaMpf\nlcIaDijMdu0UTxUO+rISbjVpfL6HswTDUan6LhhxSa9F3zesLqgClKZIqzR8HCtM\n83QwK+kiW00D3pVZT4qHfFouoPrszP/qm/17wjxBmk83rKKsF2AnmipBaHR+MHou\ntCarJV35//h6z6m0VnAdrYhREif34s8H0pYbKng8oQKBgQD2lCbQu7W/FDu+D4u2\nF9wXdjZGplwUHaldfMUsMvawMSt86JYg9yVCHPFnWLhCBYT9Q1B1biqXu5YHwvyi\nF/SCVDBaN1pLAkNF5i3McgA2Zw9TbFwinJFpZSa5hSdBiZgpaFZj0KhJqA2ayaSQ\nwbTt1aN2oix1wdd9VU7cb5v6GQKBgQDmyJ5JUee6Vc6r/iucO4JkTijzwfPkSqOc\nzC7YmcWAE8oTWZf5ozM4vtuUhAyrfiHBaT8uUbyb3+E6MqRrZJmaAPEk9ALOvmZC\nvSZD5htzzUsLi7bR7e9PJjXoT+3V1EB3VyHnMv6LCbx/vSs/XI8VrahlDoJAW4rP\nUgGE703HtQKBgQCeIaLG6CqFMQejOrsBe0m1biUep9+TMvaDstmMH97eXZojD9H/\nsB+fx4n1GguIo5uHBB1cQdtk1XNA5QY5OZ2f2zfrE2Z/hiL4d8ZVP6LtQKiuemaX\n98q1SZ5NCZyERiZkH7qPZqgWHIUlCD3Wa7OJdyHOmfBjUH3Ord/WNGlWOQKBgQCv\nRLVRoa6HSRuIa6PbJybD3sgjN61uN3FCZ588SKxBtMXHJEfTAyqncet5Q0AMDeK8\n7J1bJCBFkSWP+V39YY119Dkvg1GOifNHxDcHYf5/V+4iep0Bmd4hEjfmkq1hs6yx\n9a5907CVD3Pk31m06SqRoC0/cmFhVyR4hyM4PjWn8QKBgFz97Xe4VlllQ4v1lY3g\n1LXoF3oVBAcIiDOfnJuJKKUNJuQPfp7Z2/gisX/8RDPO+iBqKesUQxTKC2v6MOue\nYMR7L8AAn1wBFU5dioARmfBcVWBOpMZIHzHUqsnTqGzuIPTfnaZWxz13PbBxEiGS\n+NeMNAdZn3grwXTdcD3VBVHs\n-----END RSA TESTING KEY-----") as [byte]

function testing_key(s: string) -> string {
    return strings::replace_all(s, "TESTING KEY", "PRIVATE KEY")
}

// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package smtp implements the Simple Mail Transfer Protocol as defined in RFC 5321.
// It also implements the following extensions:
//
//	8BITMIME  RFC 1652
//	AUTH      RFC 2554
//	STARTTLS  RFC 3207
//
// Additional extensions may be handled by clients.
//
// The smtp package is frozen and is not accepting new features.
// Some external packages provide more functionality. See:
//
//	https://godoc.org/?q=smtp

// Translated from go1.27.5 src/net/smtp/smtp.go
module smtp

import crypto.tls
import encoding.base64
import errors
import fmt
import io
import net
import net.textproto
import strings

// A Client represents a client connection to an SMTP server.
export struct Client {
    export text: &textproto::Conn,
    conn: net::Conn,
    tls: boolean,
    server_name: string,
    ext: {string: string},
    auth_field: [string],
    local_name: string,
    did_hello: boolean,
    hello_error: Error,
}

// dial returns a new `Client` connected to an SMTP server at addr.
// The addr must include a port, as in "mail.example.com:smtp".
export function dial(addr: string) -> (&Client, Error) {
    let (conn, err) = net::dial("tcp", addr)
    if err != nil {
        return (nil, err)
    }
    let (host, _, _) = net::split_host_port(addr)
    return new_client(conn, host)
}

// new_client returns a new `Client` using an existing connection and host as a
// server name to be used when authenticating.
export function new_client(conn: net::Conn, host: string) -> (&Client, Error) {
    let mutable text = textproto::new_conn(conn)
    let (_, _, err) = text.reader.read_response(220)
    if err != nil {
        text.close()
        return (nil, err)
    }
    let mutable c = &Client { text: text, conn: conn, server_name: host, local_name: "localhost" }
    (_, c.tls) = try_as<&tls::Conn>(conn)
    return (c, nil)
}

// Client.close closes the connection.
export function (mutable c: &Client).close() -> Error {
    return c.text.close()
}

// Client.hello_inner runs a hello exchange if needed.
function (mutable c: &Client).hello_inner() -> Error {
    if not c.did_hello {
        c.did_hello = true
        let err = c.ehlo()
        if err != nil {
            c.hello_error = c.helo()
        }
    }
    return c.hello_error
}

// Client.hello sends a HELO or EHLO to the server as the given host name.
// Calling this method is only necessary if the client needs control
// over the host name used. The client will introduce itself as "localhost"
// automatically otherwise. If Hello is called, it must be called before
// any of the other methods.
export function (mutable c: &Client).hello(local_name: string) -> Error {
    {
        let err = validate_line(local_name)
        if err != nil {
            return err
        }
    }
    if c.did_hello {
        return errors::new("smtp: Hello called after other methods")
    }
    c.local_name = local_name
    return c.hello_inner()
}

// Client.cmd is a convenience function that sends a command and returns the response
function (mutable c: &Client).cmd(expect_code: integer, format: string, args: [any]...) -> (integer, string, Error) {
    let (id, mutable err) = c.text.cmd(format, args...)
    if err != nil {
        return (0, "", err)
    }
    c.text.pipeline.start_response(id)
    defer c.text.pipeline.end_response(id)
    let mutable code: integer = 0
    let mutable msg: string = ""
    (code, msg, err) = c.text.reader.read_response(expect_code)
    return (code, msg, err)
}

// Client.helo sends the HELO greeting to the server. It should be used only when the
// server does not support ehlo.
function (mutable c: &Client).helo() -> Error {
    c.ext = nil
    let (_, _, err) = c.cmd(250, "HELO %s", c.local_name)
    return err
}

// Client.ehlo sends the EHLO (extended hello) greeting to the server. It
// should be the preferred greeting for servers that support it.
function (mutable c: &Client).ehlo() -> Error {
    let (_, msg, err) = c.cmd(250, "EHLO %s", c.local_name)
    if err != nil {
        return err
    }
    let mutable ext = ({string: string})::new()
    let mutable ext_list = strings::split(msg, "\n")
    if ext_list.length() > 1 {
        ext_list = ext_list[1..]
        for line in ext_list {
            let (k, v, _) = strings::cut(line, " ")
            ext[k] = v
        }
    }
    {
        let (mechs, ok) = ext["AUTH"]
        if ok {
            c.auth_field = strings::split(mechs, " ")
        }
    }
    c.ext = ext
    return err
}

// Client.start_tls sends the STARTTLS command and encrypts all further communication.
// Only servers that advertise the STARTTLS extension support this function.
export function (mutable c: &Client).start_tls(config: &tls::Config) -> Error {
    {
        let err = c.hello_inner()
        if err != nil {
            return err
        }
    }
    let (_, _, err) = c.cmd(220, "STARTTLS")
    if err != nil {
        return err
    }
    c.conn = tls::client(c.conn, config)
    c.text = textproto::new_conn(c.conn)
    c.tls = true
    return c.ehlo()
}

// Client.tls_connection_state returns the client's TLS connection state.
// The return values are their zero values if `Client.start_tls` did
// not succeed.
export function (c: &Client).tls_connection_state() -> (tls::ConnectionState, boolean) {
    let state = tls::ConnectionState {}
    let mutable ok: boolean = false
    let mutable tc: &tls::Conn = nil
    (tc, ok) = try_as<&tls::Conn>(c.conn)
    if not ok {
        return (state, ok)
    }
    return (tc.connection_state(), true)
}

// Client.verify checks the validity of an email address on the server.
// If Verify returns nil, the address is valid. A non-nil return
// does not necessarily indicate an invalid address. Many servers
// will not verify addresses for security reasons.
export function (mutable c: &Client).verify(addr: string) -> Error {
    {
        let err = validate_line(addr)
        if err != nil {
            return err
        }
    }
    {
        let err = c.hello_inner()
        if err != nil {
            return err
        }
    }
    let (_, _, err) = c.cmd(250, "VRFY %s", addr)
    return err
}

// Client.auth authenticates a client using the provided authentication mechanism.
// A failed authentication closes the connection.
// Only servers that advertise the AUTH extension support this function.
export function (mutable c: &Client).auth(a: Auth) -> Error {
    {
        let err = c.hello_inner()
        if err != nil {
            return err
        }
    }
    let mutable encoding = base64::std_encoding
    let (mech, mutable resp, mutable err) = a.start(&ServerInfo { name: c.server_name, tls: c.tls, auth: c.auth_field })
    if err != nil {
        c.quit()
        return err
    }
    let mutable resp64 = ([byte])::with_length(encoding.encoded_len(resp.length()))
    encoding.encode(resp64, resp)
    let mutable code: integer = 0
    let mutable msg64: string = ""
    (code, msg64, err) = c.cmd(0, "%s", strings::trim_space(fmt::sprintf("AUTH %s %s", mech, resp64)))
    while err == nil {
        let mutable msg: [byte] = nil
        when code is {
            334 => {
                (msg, err) = encoding.decode_string(msg64)
            }
            235 => {
                msg = msg64 as [byte]
            }
            _ => {
                err = &textproto::ErrorValue { code: code, msg: msg64 }
            }
        }
        if err == nil {
            (resp, err) = a.next(msg, code == 334)
        }
        if err != nil {
            c.cmd(501, "*")
            c.quit()
            break
        }
        if resp == nil {
            break
        }
        resp64 = ([byte])::with_length(encoding.encoded_len(resp.length()))
        encoding.encode(resp64, resp)
        (code, msg64, err) = c.cmd(0, "%s", resp64)
    }
    return err
}

// Client.mail issues a MAIL command to the server using the provided email address.
// If the server supports the 8BITMIME extension, Mail adds the BODY=8BITMIME
// parameter. If the server supports the SMTPUTF8 extension, Mail adds the
// SMTPUTF8 parameter.
// This initiates a mail transaction and is followed by one or more `Client.rcpt` calls.
export function (mutable c: &Client).mail(from: string) -> Error {
    {
        let err = validate_line(from)
        if err != nil {
            return err
        }
    }
    {
        let err = c.hello_inner()
        if err != nil {
            return err
        }
    }
    let mutable cmd_str = "MAIL FROM:<%s>"
    if c.ext != nil {
        {
            let (_, ok) = c.ext["8BITMIME"]
            if ok {
                cmd_str += " BODY=8BITMIME"
            }
        }
        {
            let (_, ok) = c.ext["SMTPUTF8"]
            if ok {
                cmd_str += " SMTPUTF8"
            }
        }
    }
    let (_, _, err) = c.cmd(250, cmd_str, from)
    return err
}

// Client.rcpt issues a RCPT command to the server using the provided email address.
// A call to Rcpt must be preceded by a call to `Client.mail` and may be followed by
// a `Client.data` call or another Rcpt call.
export function (mutable c: &Client).rcpt(to: string) -> Error {
    {
        let err = validate_line(to)
        if err != nil {
            return err
        }
    }
    let (_, _, err) = c.cmd(25, "RCPT TO:<%s>", to)
    return err
}

struct DataCloser {
    c: &Client,
    export write_closer: io::WriteCloser,
}

export function (self_recv: DataCloser).write(p: [byte]) -> (integer, Error) {
    return self_recv.write_closer.write(p)
}

export function (mutable d: &DataCloser).close() -> Error {
    d.write_closer.close()
    let (_, _, err) = d.c.text.reader.read_response(250)
    return err
}

// Client.data issues a DATA command to the server and returns a writer that
// can be used to write the mail headers and body. The caller should
// close the writer before calling any more methods on c. A call to
// Data must be preceded by one or more calls to `Client.rcpt`.
export function (mutable c: &Client).data() -> (io::WriteCloser, Error) {
    let (_, _, err) = c.cmd(354, "DATA")
    if err != nil {
        return (nil, err)
    }
    return (&DataCloser { c: c, write_closer: c.text.writer.dot_writer() }, nil)
}

let mutable test_hook_start_tls: (&tls::Config) -> unit = nil

// send_mail connects to the server at addr, switches to TLS if
// possible, authenticates with the optional mechanism a if possible,
// and then sends an email from address from, to addresses to, with
// message msg.
// The addr must include a port, as in "mail.example.com:smtp".
// The addresses in the to parameter are the SMTP RCPT addresses.
// The msg parameter should be an RFC 822-style email with headers
// first, a blank line, and then the message body. The lines of msg
// should be CRLF terminated. The msg headers should usually include
// fields such as "From", "To", "Subject", and "Cc".  Sending "Bcc"
// messages is accomplished by including an email address in the to
// parameter but not including it in the msg headers.
// The SendMail function and the net/smtp package are low-level
// mechanisms and provide no support for DKIM signing, MIME
// attachments (see the mime/multipart package), or other mail
// functionality. Higher-level packages exist outside of the standard
// library.
export function send_mail(addr: string, a: Auth, from: string, to: [string], msg: [byte]) -> Error {
    {
        let err = validate_line(from)
        if err != nil {
            return err
        }
    }
    for recp in to {
        {
            let err = validate_line(recp)
            if err != nil {
                return err
            }
        }
    }
    let (mutable c, mutable err) = dial(addr)
    if err != nil {
        return err
    }
    defer c.close()
    {
        err = c.hello_inner()
        if err != nil {
            return err
        }
    }
    {
        let (ok, _) = c.extension("STARTTLS")
        if ok {
            let config = &tls::Config { server_name: c.server_name }
            if test_hook_start_tls != nil {
                test_hook_start_tls(config)
            }
            {
                err = c.start_tls(config)
                if err != nil {
                    return err
                }
            }
        }
    }
    if a != nil and c.ext != nil {
        {
            let (_, ok) = c.ext["AUTH"]
            if not ok {
                return errors::new("smtp: server doesn't support AUTH")
            }
        }
        {
            err = c.auth(a)
            if err != nil {
                return err
            }
        }
    }
    {
        err = c.mail(from)
        if err != nil {
            return err
        }
    }
    for addr in to {
        {
            err = c.rcpt(addr)
            if err != nil {
                return err
            }
        }
    }
    let mutable w: io::WriteCloser = nil
    (w, err) = c.data()
    if err != nil {
        return err
    }
    (_, err) = w.write(msg)
    if err != nil {
        return err
    }
    err = w.close()
    if err != nil {
        return err
    }
    return c.quit()
}

// Client.extension reports whether an extension is support by the server.
// The extension name is case-insensitive. If the extension is supported,
// Extension also returns a string that contains any parameters the
// server specifies for the extension.
export function (mutable c: &Client).extension(mutable ext: string) -> (boolean, string) {
    {
        let err = c.hello_inner()
        if err != nil {
            return (false, "")
        }
    }
    if c.ext == nil {
        return (false, "")
    }
    ext = strings::to_upper(ext)
    let (param, ok) = c.ext[ext]
    return (ok, param)
}

// Client.reset sends the RSET command to the server, aborting the current mail
// transaction.
export function (mutable c: &Client).reset() -> Error {
    {
        let err = c.hello_inner()
        if err != nil {
            return err
        }
    }
    let (_, _, err) = c.cmd(250, "RSET")
    return err
}

// Client.noop sends the NOOP command to the server. It does nothing but check
// that the connection to the server is okay.
export function (mutable c: &Client).noop() -> Error {
    {
        let err = c.hello_inner()
        if err != nil {
            return err
        }
    }
    let (_, _, err) = c.cmd(250, "NOOP")
    return err
}

// Client.quit sends the QUIT command and closes the connection to the server.
export function (mutable c: &Client).quit() -> Error {
    c.hello_inner()
    let (_, _, err) = c.cmd(221, "QUIT")
    if err != nil {
        return err
    }
    return c.text.close()
}

// validate_line checks to see if a line has CR or LF as per RFC 5321.
function validate_line(line: string) -> Error {
    if strings::contains_any(line, "\n\r") {
        return errors::new("smtp: A line must not contain CR or LF")
    }
    return nil
}

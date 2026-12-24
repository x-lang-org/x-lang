import bytes
import os
import smtp
import testing
import textproto
import tls

function starttls_checks(addr: string) {
    when smtp.dial(addr) is {
        Result.error(problem: e) => { testing.fail("dial: " + e.message) }
        Result.ok(value: client_value) => {
            let mutable client = client_value
            when smtp.client_hello(client, "localhost") is {
                Result.error(problem: e) => { testing.fail("hello: " + e.message) }
                Result.ok(value: _) => { }
            }
            let config = tls.insecure_config("localhost")
            when smtp.client_start_tls(client, config) is {
                Result.error(problem: e) => { testing.fail("starttls: " + e.message) }
                Result.ok(value: _) => { }
            }
            when smtp.client_hello(client, "localhost") is {
                Result.error(problem: e) => { testing.fail("hello tls: " + e.message) }
                Result.ok(value: _) => { }
            }
            let state_option = smtp.client_tls_connection_state(client)
            when state_option is {
                Option.none => { testing.fail("expected TLS connection state") }
                Option.some(value: state) => {
                    testing.equal(state.version, 772, "TLS 1.3 connection state")
                    testing.equal(state.handshake_complete, true, "handshake complete")
                    testing.equal(state.server_name, "localhost", "TLS server name")
                }
            }
            when client.text is {
                Option.none => { testing.fail("expected client text connection") }
                Option.some(value: text_conn_value) => {
                    let mutable text_conn = text_conn_value
                    when textproto.conn_printf_line(text_conn, "NOOP") is {
                        Result.error(problem: e) => { testing.fail("text write: " + e.message) }
                        Result.ok(value: _) => { }
                    }
                    when textproto.conn_read_response(text_conn, 250) is {
                        Result.error(problem: e) => { testing.fail("text read: " + e.message) }
                        Result.ok(value: response) => { testing.equal(response.code, 250, "text response code") }
                    }
                }
            }
            let auth = smtp.plain_auth("", "user", "pass", client.host)
            when smtp.client_auth(client, auth) is {
                Result.error(problem: e) => { testing.fail("auth: " + e.message) }
                Result.ok(value: _) => { }
            }
            when smtp.client_mail(client, "sender@example.com") is {
                Result.error(problem: e) => { testing.fail("mail: " + e.message) }
                Result.ok(value: _) => { }
            }
            when smtp.client_rcpt(client, "rcpt@example.com") is {
                Result.error(problem: e) => { testing.fail("rcpt: " + e.message) }
                Result.ok(value: _) => { }
            }
            when smtp.client_data_begin(client) is {
                Result.error(problem: e) => { testing.fail("data: " + e.message) }
                Result.ok(value: _) => { }
            }
            when smtp.client_data_write(client, bytes.from_string("Subject: hi\r\n\r\nhello tls\r\n")) is {
                Result.error(problem: e) => { testing.fail("data write: " + e.message) }
                Result.ok(value: _) => { }
            }
            when smtp.client_data_end(client) is {
                Result.error(problem: e) => { testing.fail("data end: " + e.message) }
                Result.ok(value: _) => { }
            }
            when smtp.client_quit(client) is {
                Result.error(problem: e) => { testing.fail("quit: " + e.message) }
                Result.ok(value: _) => { }
            }
        }
    }
}

function sendmail_checks(addr: string) {
    let auth = smtp.plain_auth("", "user", "pass", "127.0.0.1")
    let mutable recipients: [string] = ["rcpt@example.com"]
    let message = bytes.from_string("Subject: sendmail\r\n\r\nbody\r\n")
    when smtp.send_mail(addr, Option.some(value: auth), "sender@example.com", recipients, message) is {
        Result.error(problem: e) => { testing.fail("send_mail: " + e.message) }
        Result.ok(value: _) => { }
    }
}

function main() {
    let bad = smtp.send_mail("127.0.0.1:1", Option.none, "a@example.com", ["b@example.com"], bytes.from_string("x"))
    let mutable bad_error = false
    when bad is {
        Result.error(problem: _) => { bad_error = true }
        Result.ok(value: _) => { }
    }
    testing.is_true(bad_error, "send_mail dial failure")
    if os.environment_present("X_SMTP_TLS_TEST_ADDR") then {
        starttls_checks(os.environment_or("X_SMTP_TLS_TEST_ADDR", ""))
    } else {
        print("smtp starttls live test skipped (set X_SMTP_TLS_TEST_ADDR=127.0.0.1:PORT)")
    }
    if os.environment_present("X_SMTP_SENDMAIL_TEST_ADDR") then {
        sendmail_checks(os.environment_or("X_SMTP_SENDMAIL_TEST_ADDR", ""))
    } else {
        print("smtp sendmail live test skipped (set X_SMTP_SENDMAIL_TEST_ADDR=127.0.0.1:PORT)")
    }
    print("smtp tls ok")
}

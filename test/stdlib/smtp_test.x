import base64
import bytes
import errors
import os
import smtp
import strings
import testing

function smtp_live_checks(address: string) {
    let dial_result = smtp.dial(address)
    when dial_result is {
        Result.ok(value: client_value) => {
            let mutable client = client_value
            when smtp.client_hello(client, "client.local") is {
                Result.ok(value: u) => {
                    testing.is_true(smtp.client_extension(client, "AUTH"), "smtp AUTH extension")
                    testing.is_true(smtp.client_extension(client, "SIZE"), "smtp SIZE extension")
                    testing.is_false(smtp.client_extension(client, "STARTTLS"), "smtp STARTTLS absent")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let auth = smtp.plain_auth("", "user", "pass", "127.0.0.1")
            when smtp.client_auth(client, auth) is {
                Result.ok(value: u) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when smtp.client_mail(client, "sender@example.com") is {
                Result.ok(value: u) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when smtp.client_rcpt(client, "rcpt@example.com") is {
                Result.ok(value: u) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when smtp.client_data_begin(client) is {
                Result.ok(value: u) => {
                    when smtp.client_data_write(client, bytes.from_string("hello\r\n.leading dot\r\n")) is {
                        Result.ok(value: w) => { }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    when smtp.client_data_end(client) is {
                        Result.ok(value: e2) => { }
                        Result.error(problem: e2) => { testing.fail(e2.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when smtp.client_noop(client) is {
                Result.ok(value: u) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when smtp.client_reset(client) is {
                Result.ok(value: u) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when smtp.client_verify(client, "test") is {
                Result.ok(value: u) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when smtp.client_quit(client) is {
                Result.ok(value: u) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            print("smtp live ok")
        }
        Result.error(problem: e) => { testing.fail("smtp dial: " + e.message) }
    }
}

function main() {
    let plain = smtp.plain_auth("", "tim", "tanstaaftanstaaf", "mail.example.com")
    let tls_info = SmtpServerInfo(name: "mail.example.com", tls: true, auth: [])
    when smtp.auth_start(plain, tls_info) is {
        Result.ok(value: pair) => {
            let (proto, data) = pair
            testing.equal(proto, "PLAIN", "plain auth protocol")
            let mutable expected = bytes.new()
            bytes.append(expected, 0)
            bytes.append_string(expected, "tim")
            bytes.append(expected, 0)
            bytes.append_string(expected, "tanstaaftanstaaf")
            testing.is_true(bytes.equal(data, expected), "plain auth payload")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let plain_info = SmtpServerInfo(name: "mail.example.com", tls: false, auth: [])
    when smtp.auth_start(plain, plain_info) is {
        Result.ok(value: pair) => { testing.fail("plain auth allowed over unencrypted non-localhost") }
        Result.error(problem: e) => { testing.equal(e.message, "smtp: unencrypted connection", "plain auth tls requirement") }
    }
    let cram = smtp.cram_md5_auth("tim", "tanstaaftanstaaf", "mail.example.com")
    when smtp.auth_start(cram, tls_info) is {
        Result.ok(value: pair) => {
            let (proto, data) = pair
            testing.equal(proto, "CRAM-MD5", "cram protocol")
            testing.equal(bytes.length(data), 0, "cram start payload empty")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when smtp.auth_next(cram, bytes.from_string("<1896.697170952@postoffice.reston.mci.net>"), true) is {
        Result.ok(value: reply) => {
            when bytes.to_string(reply) is {
                Result.ok(value: text) => { testing.equal(text, "tim b913a602c7eda7a495b4e6e7334d3890", "cram-md5 response") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    if os.environment_present("X_SMTP_TEST_ADDR") then {
        smtp_live_checks(os.environment_or("X_SMTP_TEST_ADDR", ""))
    } else {
        print("smtp live test skipped (set X_SMTP_TEST_ADDR=127.0.0.1:PORT with a test SMTP server)")
    }
    print("smtp ok")
}

import bytes
import mail
import testing

function main() {
    when mail.parse_address("Alice Example <alice@example.com>") is {
        Result.ok(value: a) => {
            testing.equal(a.name, "Alice Example", "address name")
            testing.equal(a.address, "alice@example.com", "address addr")
            testing.equal(mail.address_string(a), "Alice Example <alice@example.com>", "address string")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when mail.parse_address("\"Doe, John\" <john.doe@example.org>") is {
        Result.ok(value: a) => {
            testing.equal(a.name, "Doe, John", "quoted name")
            testing.equal(a.address, "john.doe@example.org", "quoted addr")
            testing.equal(mail.address_string(a), "\"Doe, John\" <john.doe@example.org>", "quoted roundtrip")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when mail.parse_address("bare@example.net") is {
        Result.ok(value: a) => {
            testing.equal(a.name, "", "bare name")
            testing.equal(mail.address_string(a), "bare@example.net", "bare string")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when mail.parse_address("not an address") is {
        Result.ok(value: a) => { testing.fail("invalid address accepted") }
        Result.error(problem: e) => { }
    }
    when mail.parse_address_list("Alice <alice@example.com>, \"Bob B.\" <bob@example.com>, carol@example.com") is {
        Result.ok(value: list) => {
            testing.equal(list.length(), 3, "address list length")
            testing.equal(list[1].name, "Bob B.", "address list name")
            testing.equal(list[2].address, "carol@example.com", "address list addr")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when mail.parse_date("Mon, 02 Jan 2006 15:04:05 -0700") is {
        Result.ok(value: d) => { testing.equal(d, "2006-01-02T15:04:05-07:00", "parse date rfc5322") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when mail.parse_date("2 Jan 2006 03:04 +0000") is {
        Result.ok(value: d) => { testing.equal(d, "2006-01-02T03:04:00+00:00", "parse date obs") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when mail.parse_date("Tue, 01 Feb 2022 10:20:30 GMT") is {
        Result.ok(value: d) => { testing.equal(d, "2022-02-01T10:20:30+00:00", "parse date gmt") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when mail.parse_date("garbage date") is {
        Result.ok(value: d) => { testing.fail("bad date accepted") }
        Result.error(problem: e) => { }
    }
    let raw = "From: Alice <alice@example.com>\r\nTo: Bob <bob@example.com>,\r\n Carol <carol@example.com>\r\nSubject: Hello\r\nDate: Mon, 02 Jan 2006 15:04:05 +0100\r\nX-Empty:\r\n\r\nBody line 1\r\nBody line 2\r\n"
    let data = bytes.from_string(raw)
    when mail.read_message(data) is {
        Result.ok(value: msg) => {
            testing.equal(mail.header_get(msg.header, "from"), "Alice <alice@example.com>", "header get")
            testing.equal(mail.header_get(msg.header, "subject"), "Hello", "header subject")
            testing.equal(mail.header_get(msg.header, "x-empty"), "", "header empty value")
            let to = mail.header_address_list(msg.header, "to")
            when to is {
                Result.ok(value: list) => {
                    testing.equal(list.length(), 2, "to list length")
                    testing.equal(list[1].address, "carol@example.com", "folded header parsed")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when mail.header_date(msg.header, "date") is {
                Result.ok(value: d) => { testing.equal(d, "2006-01-02T15:04:05+01:00", "header date") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when mail.header_date(msg.header, "missing") is {
                Result.ok(value: d) => { testing.fail("missing header accepted") }
                Result.error(problem: e) => { testing.equal(e.message, mail.ERR_HEADER_NOT_PRESENT, "missing header error") }
            }
            when bytes.to_string(msg.body) is {
                Result.ok(value: body) => { testing.equal(body, "Body line 1\r\nBody line 2\r\n", "message body") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let parser = mail.new_address_parser()
    when mail.address_parser_parse_list(parser, "a@example.com, b@example.com") is {
        Result.ok(value: list) => { testing.equal(list.length(), 2, "parser list") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("mail ok")
}

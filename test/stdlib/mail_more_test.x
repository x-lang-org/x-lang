import mail
import mime
import testing

function main() {
    let decoder = MimeWordDecoder(charset_reader: false)
    let parser = MailAddressParser(strict: false, word_decoder: Option.some(value: decoder))
    when mail.address_parser_parse(parser, "=?utf-8?B?Sm9obiBEb2U=?= <john@example.com>") is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: address) => {
            testing.equal(address.name, "John Doe", "base64 word decoded name")
            testing.equal(address.address, "john@example.com", "word decoded address")
        }
    }
    when mail.address_parser_parse_list(parser, "=?utf-8?Q?Alice_=26_Bob?= <a@example.com>, carol@example.com") is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: addresses) => {
            testing.equal(addresses.length(), 2, "list length")
            testing.equal(addresses[0].name, "Alice & Bob", "q word decoded name")
            testing.equal(addresses[1].address, "carol@example.com", "second address")
        }
    }
    let default_parser = mail.new_address_parser()
    when mail.address_parser_parse(default_parser, "Plain <plain@example.com>") is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: address) => {
            testing.equal(address.name, "Plain", "default parser name")
        }
    }
    print("mail more ok")
}

import testing
import bytes
import x509
import zcryptoalg

function main() {
    let ext = zcryptoalg.tls_extension(43, bytes.from_string("abc"))
    testing.equal(bytes.length(ext), 7)
    when bytes.get(ext, 0) is {
        Option.some(value: b0) => { testing.equal(b0, 0) }
        Option.none => { testing.fail("missing byte") }
    }
    when bytes.get(ext, 1) is {
        Option.some(value: b1) => { testing.equal(b1, 43) }
        Option.none => { testing.fail("missing byte") }
    }
    when bytes.get(ext, 3) is {
        Option.some(value: b3) => { testing.equal(b3, 3) }
        Option.none => { testing.fail("missing byte") }
    }
    let dec = zcryptoalg.tls_decoder_new(5)
    testing.is_false(zcryptoalg.tls_decoder_eof(dec))
    let dec2 = ZigTlsDecoder(length: 5, position: 5)
    testing.is_true(zcryptoalg.tls_decoder_eof(dec2))
    let pool = zcryptoalg.bundle_deinit(x509.new_cert_pool())
    let res = zcryptoalg.bundle_rescan(pool, ["not a pem"])
    when res is {
        Result.ok(value: pair) => {
            let (pool2, added) = pair
            testing.equal(added, 0)
        }
        Result.error(problem: e) => { testing.fail("rescan unexpectedly errored") }
    }
    let chain = zcryptoalg.chain_deinit([])
    testing.equal(chain.length(), 0)
    print("zcryptoalg ok")
}

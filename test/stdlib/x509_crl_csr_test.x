import bigint
import bytes
import hex
import testing
import x509

function decode(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { testing.fail("hex: " + e.message) }
    }
    return bytes.new()
}

function main() {
    let ca_der = decode("308201253081cca003020102020101300a06082a8648ce3d04030230123110300e06035504030c0754657374204341301e170d3236303130313030303030305a170d3335313233303030303030305a30123110300e06035504030c07546573742043413059301306072a8648ce3d020106082a8648ce3d03010703420004e970d7d70ad490a2d46641ca33009c00f1352105af004cb1e4580179ad6d15938866240dea99b2ba3e09104a713c8b692f9c3480acf23d0f290356eee2672ae1a3133011300f0603551d130101ff040530030101ff300a06082a8648ce3d0403020348003045022100d76e0b8ea7b36f687bfe873cfd162190f36633640b86dd25e0bc3a5c5c81512302202e10cd1fe2f6399a36fd34b58f1c4425cb029c934aaf0a9721762b736f8f5cb1")
    when x509.parse_certificate(ca_der) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: ca) => {
            let csr_der = decode("3081d0307802010030163114301206035504030c0b6373722e6578616d706c653059301306072a8648ce3d020106082a8648ce3d03010703420004bfa88478d3ee4d85be7dfa30c7b5ba2e73ae0cbb3af84463f9eea840981faa8a69fcac96c03b0075dcb58313cc9664246bbe7b36ebbdf5a1ab483dafd6944b1da000300a06082a8648ce3d0403020348003045022066b3005b5b9852a22bb6dd8384d2475edfc8a57190059276859af4145b700a91022100dd5b4af53e734fa220cbf22defdde07525665c6608c93af410bf8b22b4d2e54e")
            when x509.parse_certificate_request(csr_der) is {
                Result.error(problem: e) => { testing.fail(e.message) }
                Result.ok(value: csr) => {
                    testing.equal(csr.public_key_algorithm, "ECDSA", "csr public key algorithm")
                    testing.equal(bytes.length(csr.raw_signature_algorithm) > 0, true, "csr raw signature algorithm")
                    when x509.certificate_request_check_signature(csr) is {
                        Result.ok(value: u) => { }
                        Result.error(problem: e) => { testing.fail("csr check signature: " + e.message) }
                    }
                }
            }
            let crl_der = decode("3081ee308196020101300a06082a8648ce3d04030230123110300e06035504030c0754657374204341170d3236303130313030303030305a170d3236303133313030303030305a3022302002012a170d3236303130313030303030305a300c300a0603551d1504030a0101a02f302d300a0603551d140403020107301f0603551d2304183016801436685931d9f673a65813ae1e265643f1217a8702300a06082a8648ce3d04030203470030440220543a20620122a34859e9adfc4d7bfaa96be63f2c678ccb728e2d1eae8101863202201c6258d7eeb7e267553f970fabc6d2c5581a4f30f89d7a0c9f8fccf79d3aa285")
            when x509.parse_crl(crl_der) is {
                Result.error(problem: e) => { testing.fail(e.message) }
                Result.ok(value: crl) => {
                    testing.equal(bigint.to_string(crl.number), "7", "crl number")
                    testing.equal(crl.authority_key_id.length() > 0, true, "crl authority key id")
                    testing.equal(bytes.length(crl.raw_issuer) > 0, true, "crl raw issuer")
                    testing.equal(bytes.length(crl.raw_signature_algorithm) > 0, true, "crl raw sig alg")
                    testing.equal(crl.extensions.length(), 2, "crl extensions count")
                    when x509.revocation_list_check_signature_from(crl, ca) is {
                        Result.ok(value: u) => { }
                        Result.error(problem: e) => { testing.fail("crl check signature: " + e.message) }
                    }
                    let opts = x509.verify_options()
                    testing.equal(opts.dns_name, "", "verify options default")
                }
            }
        }
    }
    print("x509 crl csr ok")
}

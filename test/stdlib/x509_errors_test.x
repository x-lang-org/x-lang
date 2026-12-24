import bytes
import errors
import hex
import pkix
import testing
import x509

function decode_hex(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { testing.fail("hex: " + e.message) }
    }
    return bytes.new()
}

function array_has(items: [string], wanted: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == wanted then { return true }
        i += 1
    }
    return false
}

function main() {
    let csr_der = decode_hex("3082014f3081f6020100301a3118301606035504030c0f6373722e6578616d706c652e636f6d3059301306072a8648ce3d020106082a8648ce3d03010703420004796b6ef90646a8be8e2d25a07d7121a0d36496832e9349eadf406bf96962fd6342c5aa8f72da92c2f5bb003e710f9e85379cba04f4e113d7640ef6b6356dedd9a07a300f06042a03040531070c0568656c6c6f306706092a864886f70d01090e315a305830460603551d11043f303d820f616c742e6578616d706c652e636f6d810d61406578616d706c652e636f6d8704c0000201861568747470733a2f2f6578616d706c652e636f6d2f78300e0603551d0f0101ff040403020780300a06082a8648ce3d040302034800304502205abc2889a5667555fab3ddf13703fb51ee865d55df68bd93465630849c31f412022100ef25922a6fbeec1d9fcc32914096a9f3c40ef693bbc9b15e561451351c6b2189")
    when x509.parse_certificate_request(csr_der) is {
        Result.error(problem: e) => { testing.fail("parse csr: " + e.message) }
        Result.ok(value: request) => {
            testing.is_true(array_has(request.dns_names, "alt.example.com"), "csr dns san")
            testing.is_true(array_has(request.email_addresses, "a@example.com"), "csr email san")
            testing.is_true(array_has(request.ip_addresses, "192.0.2.1"), "csr ip san")
            testing.is_true(array_has(request.uris, "https://example.com/x"), "csr uri san")
            testing.equal(request.extensions.length(), 2, "csr requested extensions")
            testing.equal(request.attributes.length(), 2, "csr attributes count")
            testing.equal(request.attributes[0].type, "1.2.3.4.5", "csr attribute oid")
            testing.equal(request.extra_extensions.length(), 0, "csr extra extensions empty")
        }
    }
    let crl_der = decode_hex("3081c13069020101300a06082a8648ce3d04030230163114301206035504030c0b4353522054657374204341170d3236313231393034303131305a170d3236313232373034303131305a3022302002012a170d3236313231393034303131305a300c300a0603551d1504030a0101300a06082a8648ce3d0403020348003045022100b8a0cad0e41835b6edd4b1259c1c40461a45722ad7fcc7a014fe33d7629b55dd022006f35944a92ec01f5f00e13dcc0b7b687a88bee9685049cf0854e4ce59e661f8")
    when x509.parse_crl(crl_der) is {
        Result.error(problem: e) => { testing.fail("parse crl: " + e.message) }
        Result.ok(value: crl) => {
            testing.equal(crl.revoked.length(), 1, "crl revoked count")
            testing.equal(crl.revoked[0].reason_code, 1, "crl reason code key compromise")
            testing.is_true(bytes.length(crl.revoked[0].raw) > 0, "crl entry raw present")
            testing.equal(crl.revoked[0].extra_extensions.length(), 0, "crl entry extra extensions")
            testing.equal(crl.extra_extensions.length(), 0, "crl extra extensions")
        }
    }

    let dummy = x509.dummy_certificate()
    let invalid = X509CertificateInvalidError(cert: dummy, reason: x509.EXPIRED, detail: "now")
    testing.equal(x509.certificate_invalid_error_error(invalid), "x509: certificate has expired or is not yet valid: now", "certificate invalid expired message")
    let invalid_sign = X509CertificateInvalidError(cert: dummy, reason: x509.NOT_AUTHORIZED_TO_SIGN, detail: "")
    testing.equal(x509.certificate_invalid_error_error(invalid_sign), "x509: certificate is not authorized to sign other certificates", "certificate invalid sign message")
    let invalid_chains = X509CertificateInvalidError(cert: dummy, reason: x509.NO_VALID_CHAINS, detail: "detail")
    testing.equal(x509.certificate_invalid_error_error(invalid_chains), "x509: no valid chains built: detail", "no valid chains message")
    let host_err = X509HostnameError(certificate: dummy, host: "example.com")
    testing.equal(x509.hostname_error_error(host_err), "x509: certificate is not valid for any names, but wanted to match example.com", "hostname error message")
    let unknown_err = X509UnknownAuthorityError(cert: dummy)
    testing.equal(x509.unknown_authority_error_error(unknown_err), "x509: certificate signed by unknown authority", "unknown authority message")
    let roots_none = X509SystemRootsError(err: Option.none)
    testing.equal(x509.system_roots_error_error(roots_none), "x509: failed to load system roots and no roots provided", "system roots message")
    let inner = errors.new(kind: ErrorKind.invalid_input, message: "boom")
    let roots_some = X509SystemRootsError(err: Option.some(value: inner))
    testing.equal(x509.system_roots_error_error(roots_some), "x509: failed to load system roots and no roots provided; boom", "system roots wrapped message")
    when x509.system_roots_error_unwrap(roots_some) is {
        Option.some(value: unwrapped) => { testing.equal(unwrapped.message, "boom", "system roots unwrap") }
        Option.none => { testing.fail("system roots unwrap none") }
    }
    let insecure = X509InsecureAlgorithmError(algorithm: x509.SIG_MD5_WITH_RSA)
    testing.equal(x509.insecure_algorithm_error_error(insecure), "x509: cannot verify signature: insecure algorithm MD5-RSA", "insecure algorithm message")
    testing.equal(x509.constraint_violation_error_error(X509ConstraintViolationError()), "x509: invalid signature: parent certificate cannot sign this kind of certificate", "constraint violation message")
    testing.equal(x509.unhandled_critical_extension_error(X509UnhandledCriticalExtension()), "x509: unhandled critical extension", "unhandled critical message")
    testing.equal(x509.EXPIRED, 1, "expired constant")
    testing.equal(x509.NO_VALID_CHAINS, 10, "no valid chains constant")
    testing.equal(x509.ERR_UNSUPPORTED_ALGORITHM, "x509: cannot verify signature: algorithm unimplemented", "err unsupported algorithm text")
    testing.equal(x509.INCORRECT_PASSWORD_ERROR, "x509: decryption password incorrect", "incorrect password text")
    testing.equal(x509.MLDSA, "ML-DSA", "mldsa public key algorithm name")
    testing.equal(x509.MLDSA44, "ML-DSA-44", "mldsa44 signature algorithm name")

    let tbs = pkix.tbs_certificate_list_new()
    let set_record = PkixAttributeTypeAndValueSET(type: "1.2.3", value: [])
    testing.equal(set_record.type, "1.2.3", "pkix attribute set type")
    let mutable revoked: [PkixRevokedCertificate] = []
    let list = PkixCertificateList(
        raw_tbs: bytes.new(),
        signature_algorithm: PkixAlgorithmIdentifier(algorithm: "", parameters: bytes.new()),
        signature_value: bytes.new(), revoked_certificates: revoked,
        this_update: "2026-01-01T00:00:00Z", next_update: "2026-01-02T00:00:00Z",
        issuer: pkix.name_new(), tbs_cert_list: tbs)
    testing.is_true(pkix.certificate_list_has_expired(list, "2026-01-03T00:00:00Z"), "pkix list expired")
    testing.is_true(not pkix.certificate_list_has_expired(list, "2026-01-01T12:00:00Z"), "pkix list not yet expired")
    print("x509 errors ok")
}

import base64
import bigint
import bytes
import crypto
import ecdsa
import ed25519
import elliptic
import errors
import exec_ext
import filelock
import filesystem
import pkix
import process
import os
import pty
import rsa
import testing
import tls
import x509

function name_with_cn(cn: string) -> PkixName {
    let mutable name = pkix.name_new()
    name.common_name = cn
    name.organization = "X Sysnet Test"
    name.country = "US"
    return name
}

function make_ec_key(curve: EllipticCurveParams) -> X509PrivateKey {
    when ecdsa.generate_key(curve) is {
        Result.ok(value: k) => {
            return X509PrivateKey(kind: "ECDSA", rsa_key: x509.dummy_rsa_private(), ec_key: k, ed25519_seed: bytes.new())
        }
        Result.error(problem: e) => { testing.fail("ec key: " + e.message) }
    }
    return x509.dummy_private_key()
}

function self_signed(tpl: X509Certificate, priv: X509PrivateKey, alg: string) -> X509Certificate {
    let mutable template = tpl
    template.signature_algorithm = alg
    let pub_res = x509.public_key_from_private(priv)
    let mutable pub = x509.dummy_public_key()
    when pub_res is {
        Result.ok(value: p) => { pub = p }
        Result.error(problem: e) => { testing.fail("pub: " + e.message) }
    }
    when x509.create_certificate(template, template, pub, priv) is {
        Result.ok(value: der) => {
            when x509.parse_certificate(der) is {
                Result.ok(value: cert) => { return cert }
                Result.error(problem: e) => { testing.fail("parse: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("create: " + e.message) }
    }
    return x509.dummy_certificate()
}

function verify_cert(cert: X509Certificate, label: string) {
    when x509.certificate_check_signature(cert) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
}

function main() {
    // ---- ECDSA P-384 and P-521 certificates and TLS CertificateVerify ----
    let tpl384 = x509.dummy_certificate()
    let mutable t384 = tpl384
    t384.serial_number = bigint_from_integer(384)
    t384.subject = name_with_cn("p384.example.test")
    t384.issuer = name_with_cn("p384.example.test")
    t384.not_before = "2025-01-01T00:00:00Z"
    t384.not_after = "2035-01-01T00:00:00Z"
    t384.is_ca = true
    t384.basic_constraints_valid = true
    let p384_key = make_ec_key(elliptic.p384())
    let cert384 = self_signed(t384, p384_key, "ECDSA-SHA384")
    testing.equal(cert384.public_key.curve, "P-384", "p384 cert curve")
    testing.equal(cert384.signature_algorithm, "ECDSA-SHA384", "p384 sig alg")
    verify_cert(cert384, "p384 self sig")

    let mutable t521 = x509.dummy_certificate()
    t521.serial_number = bigint_from_integer(521)
    t521.subject = name_with_cn("p521.example.test")
    t521.issuer = name_with_cn("p521.example.test")
    t521.not_before = "2025-01-01T00:00:00Z"
    t521.not_after = "2035-01-01T00:00:00Z"
    t521.is_ca = true
    t521.basic_constraints_valid = true
    let p521_key = make_ec_key(elliptic.p521())
    let cert521 = self_signed(t521, p521_key, "ECDSA-SHA512")
    testing.equal(cert521.public_key.curve, "P-521", "p521 cert curve")
    testing.equal(cert521.signature_algorithm, "ECDSA-SHA512", "p521 sig alg")
    verify_cert(cert521, "p521 self sig")

    // TLS 1.3 CertificateVerify content and verification for p384/p521.
    let transcript = crypto.sha256(bytes.from_string("transcript"))
    let content = tls.certificate_verify_content(transcript)
    testing.equal(tls.scheme_matches_key(0x0503, cert384), true, "p384 scheme matches")
    testing.equal(tls.scheme_matches_key(0x0403, cert384), false, "p256 scheme rejects p384 cert")
    testing.equal(tls.scheme_matches_key(0x0603, cert521), true, "p521 scheme matches")
    testing.equal(tls.scheme_cert_algorithm(0x0804), "RSASSA-PSS", "rsae pss alg")
    testing.equal(tls.scheme_cert_algorithm(0x0403), "ECDSA", "ecdsa alg")
    let p384_ecdsa = ecdsa.private_key_from_bytes(elliptic.p384(), ecdsa.private_key_bytes(p384_key.ec_key))
    when p384_ecdsa is {
        Result.ok(value: k) => {
            when ecdsa.sign_asn1(k, content, "SHA-384") is {
                Result.ok(value: sig) => {
                    let sig_b = bytes.copy(sig)
                    testing.is_true(tls.verify_certificate_verify(cert384, 0x0503, sig_b, content), "tls verify p384 cv")
                    testing.is_false(tls.verify_certificate_verify(cert384, 0x0403, sig_b, content), "tls rejects wrong scheme")
                    let bad = bytes.copy(sig_b)
                    bytes.set(bad, bytes.length(bad) - 1, (_runtime_bytes_get(bad, bytes.length(bad) - 1) & 255) ^ 1)
                    testing.is_false(tls.verify_certificate_verify(cert384, 0x0503, bad, content), "tls rejects tampered p384 cv")
                }
                Result.error(problem: e) => { testing.fail("p384 sign: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("p384 key: " + e.message) }
    }
    let p521_ecdsa = ecdsa.private_key_from_bytes(elliptic.p521(), ecdsa.private_key_bytes(p521_key.ec_key))
    when p521_ecdsa is {
        Result.ok(value: k) => {
            when ecdsa.sign_asn1(k, content, "SHA-512") is {
                Result.ok(value: sig) => {
                    let sig_b = bytes.copy(sig)
                    testing.is_true(tls.verify_certificate_verify(cert521, 0x0603, sig_b, content), "tls verify p521 cv")
                }
                Result.error(problem: e) => { testing.fail("p521 sign: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("p521 key: " + e.message) }
    }

    // ---- RSA-PSS certificate signatures (rsa_pss_rsae) ----
    when rsa.generate_key(1024) is {
        Result.ok(value: rsa_key) => {
            let rsa_priv_x509 = X509PrivateKey(kind: "RSA", rsa_key: rsa_key, ec_key: x509.dummy_ec_private(), ed25519_seed: bytes.new())
            let mutable tr = x509.dummy_certificate()
            tr.serial_number = bigint_from_integer(900)
            tr.subject = name_with_cn("pss.example.test")
            tr.issuer = name_with_cn("pss.example.test")
            tr.not_before = "2025-01-01T00:00:00Z"
            tr.not_after = "2035-01-01T00:00:00Z"
            tr.is_ca = true
            tr.basic_constraints_valid = true
            let pss_cert = self_signed(tr, rsa_priv_x509, "SHA256-RSAPSS")
            testing.equal(pss_cert.signature_algorithm, "PSS-SHA256-32", "pss parsed alg name")
            verify_cert(pss_cert, "rsa-pss sha256 self sig")
            let sig_pss = pss_cert.signature
            let sig_copy = bytes.copy(sig_pss)
            testing.is_true(tls.verify_certificate_verify(pss_cert, 0x0804, sig_copy, pss_cert.raw_tbs), "tls verify pss_rsae_sha256 cv")
            let bad = bytes.copy(sig_copy)
            bytes.set(bad, 0, (_runtime_bytes_get(bad, 0) & 255) ^ 1)
            testing.is_false(tls.verify_certificate_verify(pss_cert, 0x0804, bad, pss_cert.raw_tbs), "tls rejects tampered pss cv")
            testing.equal(tls.scheme_matches_key(0x0804, pss_cert), true, "pss_rsae matches RSA key")
            testing.equal(tls.scheme_cert_algorithm(0x0804), "RSASSA-PSS", "scheme alg name")
            // 384/512 PSS variants verify through rsa.verify_pss directly as well.
            let h384 = rsa.sign_hash(rsa_key, "SHA-384", pss_cert.raw_tbs)
            when h384 is {
                Result.ok(value: pkcs1) => { testing.is_true(bytes.length(pkcs1) > 0, "rsa pkcs1 sha384 sign") }
                Result.error(problem: _) => { }
            }
            let digest = crypto.sha384(pss_cert.raw_tbs)
            when rsa.sign_pss(rsa_key, "SHA-384", digest, RSA_PSS_SALT_LENGTH_EQUALS_HASH) is {
                Result.ok(value: pss384) => {
                    let pub = rsa.private_key_public(rsa_key)
                    let v = rsa.verify_pss(pub, "SHA-384", digest, pss384, 48)
                    testing.is_true(errors.is_ok(v), "rsa verify pss sha384")
                    let wrong_salt = rsa.verify_pss(pub, "SHA-384", digest, pss384, 32)
                    testing.is_true(errors.is_error(wrong_salt), "rsa verify pss rejects wrong salt length")
                }
                Result.error(problem: e) => { testing.fail("pss384: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("rsa key: " + e.message) }
    }

    // ---- filelock: exclusive lock conflicts with second non-blocking open ----
    let lock_path = filesystem_temp_path("x_filelock")
    let first = filelock.try_open(lock_path, true)
    when first is {
        Result.ok(value: lock) => {
            testing.is_true(filelock.is_open(lock), "first lock open")
            let second = filelock.try_open(lock_path, true)
            testing.is_true(errors.is_kind(second, ErrorKind.would_block), "second lock would_block")
            let shared = filelock.try_open(lock_path, false)
            testing.is_true(errors.is_kind(shared, ErrorKind.would_block), "shared lock conflicts with exclusive")
            testing.is_true(errors.is_ok(filelock.unlock(lock)), "unlock ok")
            testing.is_false(filelock.is_open(lock), "lock closed after unlock")
            let third = filelock.try_open(lock_path, true)
            when third is {
                Result.ok(value: lock3) => {
                    let _ = filelock.unlock(lock3)
                    remove_lock_file(lock_path)
                }
                Result.error(problem: e) => { testing.fail("third lock: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("filelock open: " + e.message) }
    }

    // ---- pty: opens a ConPTY session on Windows and a /dev/ptmx pair on POSIX ----
    let pty_res = pty.open()
    if os.is_windows() then {
        when pty_res is {
            Result.ok(value: pair) => {
                testing.equal(pair.name, "conpty", "windows pty name")
                testing.is_true(pair.master == pair.slave, "windows pty aliases one handle")
                testing.is_true(pty.isatty(pair.master), "windows pty master is a tty")
                testing.is_true(errors.is_ok(pty.resize(pair.master, 24, 80)), "windows pty resize")
                testing.is_true(errors.is_ok(pty.close(pair.master)), "windows pty close")
                testing.is_false(pty.isatty(pair.master), "closed windows pty is not a tty")
            }
            Result.error(problem: e) => { testing.fail("pty open: " + e.message) }
        }
    } else {
        when pty_res is {
            Result.ok(value: pair) => {
                testing.is_true(pair.name.length() > 0, "pty slave name")
                testing.is_true(pty.isatty(pair.master), "pty master is a tty")
                let _ = pty.resize(pair.master, 24, 80)
                _runtime_posix_close(pair.master)
                _runtime_posix_close(pair.slave)
            }
            Result.error(problem: e) => { testing.fail("pty open: " + e.message) }
        }
    }

    // ---- exec_ext: process group isolation and kill_tree ----
    when exec_ext.start_new_group(process_program(), ["30"]) is {
        Result.ok(value: cmd) => {
            let leader = exec_ext.process_group_leader(cmd)
            when leader is {
                Result.ok(value: pgid) => {
                    if os.is_windows() then {
                        testing.is_true(pgid >= 0, "windows job leader")
                    } else {
                        testing.is_true(pgid > 0, "posix process group leader set")
                    }
                }
                Result.error(problem: e) => { testing.fail("group leader: " + e.message) }
            }
            testing.is_true(errors.is_ok(exec_ext.kill_tree(cmd)), "kill_tree ok")
            let waited = exec_ext.wait(cmd)
            testing.is_true(errors.is_ok(waited), "wait after kill_tree ok")
            testing.is_true(errors.is_ok(exec_ext.destroy(cmd)), "destroy ok")
        }
        Result.error(problem: e) => { testing.fail("start_new_group: " + e.message) }
    }

    print("own_sysnet_test ok")
}

function filesystem_temp_path(prefix: string) -> string {
    let tmp = _runtime_fs_temp_directory()
    return tmp + "/" + prefix + "_" + string(_runtime_os_process_id()) + ".lock"
}

function process_program() -> string {
    if os.is_windows() then { return "C:\\Windows\\System32\\ping.exe" }
    return "/bin/sleep"
}

function remove_lock_file(path: string) {
    let (status, payload) = _runtime_fs_remove_file(path)
}

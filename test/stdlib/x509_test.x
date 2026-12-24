import bigint
import ecdsa
import rsa
import bytes
import hex
import pkix
import testing
import x509

function from_hex(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: b) => { return b }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return bytes.new()
}


function rsa_public_from_cert(cert: X509Certificate) -> RsaPublicKey {
    return rsa.public_key(cert.public_key.rsa_n, cert.public_key.rsa_e)
}

function main() {
    let ca_der = from_hex("3082014c3081ffa003020102020101300506032b657030363112301006035504030c095465737420526f6f7431133011060355040a0c0a582054657374204f7267310b3009060355040613025553301e170d3236303130313030303030305a170d3335313233303030303030305a30363112301006035504030c095465737420526f6f7431133011060355040a0c0a582054657374204f7267310b3009060355040613025553302a300506032b65700321004b6ff68ae65af4a6f13065f599b20f9483ca8743d982376031b3f6500ec853aaa3323030300f0603551d130101ff040530030101ff301d0603551d0e04160414a57c5c2ff7bf6d2e3e8c2f8fe87d53091cf80e8e300506032b65700341001774205d2deb8e397c29c76f092333a727752cd077027fd44a4523b1a530c7e8cdc7aabe887e0689f2fe53551c6e114e1befd14e74f0f3ec072e163d548ee209")
    let leaf_der = from_hex("308201a330820155a00302010202021234300506032b657030363112301006035504030c095465737420526f6f7431133011060355040a0c0a582054657374204f7267310b3009060355040613025553301e170d3236303130313030303030305a170d3237303130313030303030305a303d3119301706035504030c106c6561662e6578616d706c652e636f6d31133011060355040a0c0a582054657374204f7267310b30090603550406130255533059301306072a8648ce3d020106082a8648ce3d030107034200048a7b68927b6e9b65507e88469514411b3e1a760666006c7f014ec185884ea2210fb93453a550c775079f2f837bd4cd33cd5965b22c306e97d915e02361770c9fa351304f302f0603551d110428302682106c6561662e6578616d706c652e636f6d82122a2e77696c642e6578616d706c652e636f6d300c0603551d130101ff04023000300e0603551d0f0101ff0404030205a0300506032b65700341002c1ebe9738e0fb98cf2a528ceace2fb90dd7fc3dd7b60f7e5151c4267eb13a88f9d8726754e8b482b3d98c9d58126a271325a86c812bf203cfa037f11ccce60b")
    let ca = x509.parse_certificate(ca_der)
    when ca is {
        Result.ok(value: root) => {
            print("ca subject=" + pkix.name_string(root.subject))
            print("ca sigalg=" + root.signature_algorithm + " isca=" + string(root.is_ca) + " version=" + string(root.version))
            testing.equal(pkix.name_string(root.subject), "C=US,O=X Test Org,CN=Test Root", "ca subject")
            testing.is_true(root.is_ca, "ca is_ca")
            testing.is_true(root.basic_constraints_valid, "ca bc valid")
            testing.equal(root.signature_algorithm, "Ed25519", "ca sig alg")
            when x509.certificate_check_signature(root) is {
                Result.ok(value: u) => { }
                Result.error(problem: e) => { testing.fail("ca self sig: " + e.message) }
            }
            let leaf = x509.parse_certificate(leaf_der)
            when leaf is {
                Result.ok(value: c) => {
                    print("leaf subject=" + pkix.name_string(c.subject) + " not_after=" + c.not_after)
                    testing.equal(c.signature_algorithm, "Ed25519", "leaf sig alg")
                    testing.equal(c.public_key_algorithm, "ECDSA", "leaf pk alg")
                    testing.equal(c.public_key.curve, "P-256", "leaf curve")
                    testing.equal(c.dns_names.length(), 2, "leaf san count")
                    testing.equal(c.dns_names[0], "leaf.example.com", "leaf san")
                    testing.equal(c.key_usage, 5, "leaf key usage")
                    testing.is_false(c.is_ca, "leaf is_ca")
                    let mut_pool = x509.new_cert_pool()
                    x509.cert_pool_add_cert(mut_pool, root)
                    when x509.verify_chain(c, mut_pool, x509.new_cert_pool(), "leaf.example.com", "2026-06-01T00:00:00Z") is {
                        Result.ok(value: u) => { }
                        Result.error(problem: e) => { testing.fail("verify chain: " + e.message) }
                    }
                    when x509.verify_chain(c, mut_pool, x509.new_cert_pool(), "a.wild.example.com", "2026-06-01T00:00:00Z") is {
                        Result.ok(value: u) => { }
                        Result.error(problem: e) => { testing.fail("verify wildcard: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("leaf parse: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("ca parse: " + e.message) }
    }
    let rsa_der = from_hex("30820306308201eea003020102020163300d06092a864886f70d01010b0500303c3118301606035504030c0f7273612e6578616d706c652e636f6d31133011060355040a0c0a582054657374204f7267310b3009060355040613025553301e170d3236303130313030303030305a170d3237303130313030303030305a303c3118301606035504030c0f7273612e6578616d706c652e636f6d31133011060355040a0c0a582054657374204f7267310b300906035504061302555330820122300d06092a864886f70d01010105000382010f003082010a0282010100dad20ae852c8b0b7a34c7494d5c9b1045d57f8e35367ed706ee6cf7c624e7c91731d8e85a9fab3ac4cb62dacc275bacee0e3253722c3da9779d9f3bc611910f8946531d42ba5640c951fa114491019f9740cc976d71a518177b95cce9461bcbbc69e95913707970ba87ecf5a37c97286ab52836efdbd2c5e585e5236cb17192de6ca8245ca2bbaed2abb443012b18d63ee707c7eebca831b498217d8d26f184a54c34075f3741928e7065225be3717cc921f36b8ba943959af2046f2890fd3720cbe26c3c996813cd9c82be4348087d4ae823d0fde0e25f9b9a2e36e3055c8ff9b6c20a258c80ec4b303d98219ccd4b7730c968dcb5e66d286d69c74452b432b0203010001a3133011300f0603551d130101ff040530030101ff300d06092a864886f70d01010b05000382010100670ca6bbc60e3b922cabd1153364f20a39da73e3d0209919ea84c3f0242a2704f06c979253384050636a595dfbf1e6f9d9103b57ac587dbdb502e7e763fb36ad6814ca1137216fa1598c9b50e2cbd27e710615c5e46e6af71f471ba36938e9cadedc4aa8cd60f68fbc4f63ae3b093a14720ab45e91279de137062e38b1fef9f935c015fddc06f2d0e9d5b1de93cbf176cedd2bd9d5a72199558417e9e93fa6b4ff43ee2f626f9d81820759d14d7deaa7972328cd933955d4a25b4bbf8f82f1ea035e1f320bb888436be488f96e87a6a98c83c526996ce42d0ad218c604c146cecf7812fcc9c62372de6ebf1a2b3765620529d7db5d88b9614997d02563220650")
    let rsa_cert = x509.parse_certificate(rsa_der)
    when rsa_cert is {
        Result.ok(value: rc) => {
            testing.equal(rc.signature_algorithm, "SHA256-RSA", "rsa sig alg")
            testing.equal(rc.public_key_algorithm, "RSA", "rsa pk alg")
            testing.is_true(rc.is_ca, "rsa is_ca")
            when x509.certificate_check_signature(rc) is {
                Result.ok(value: u) => { }
                Result.error(problem: e) => { testing.fail("rsa cert sig: " + e.message) }
            }
            let spki_der = from_hex("302a300506032b65700321004b6ff68ae65af4a6f13065f599b20f9483ca8743d982376031b3f6500ec853aa")
            when x509.parse_pkix_public_key(spki_der) is {
                Result.ok(value: pk) => {
                    testing.equal(pk.algorithm, "Ed25519", "spki ed25519")
                    testing.equal(hex.encode(x509.marshal_pkix_public_key(pk)), hex.encode(spki_der), "spki roundtrip")
                }
                Result.error(problem: e) => { testing.fail("spki parse: " + e.message) }
            }
            let ec_pkcs8 = from_hex("308187020100301306072a8648ce3d020106082a8648ce3d030107046d306b0201010420776ffe9ffd7267df8b36c56d5df38463eea909b7d90c6405a11b5b9682c598b9a144034200048a7b68927b6e9b65507e88469514411b3e1a760666006c7f014ec185884ea2210fb93453a550c775079f2f837bd4cd33cd5965b22c306e97d915e02361770c9f")
            when x509.parse_pkcs8_private_key(ec_pkcs8) is {
                Result.ok(value: ek) => {
                    testing.equal(ek.kind, "ECDSA", "pkcs8 ec kind")
                    print("ECKIND=" + ek.kind)
                }
                Result.error(problem: e) => { testing.fail("ec pkcs8: " + e.message) }
            }
            print("step ec sec1")
    let ec_sec1 = from_hex("30770201010420776ffe9ffd7267df8b36c56d5df38463eea909b7d90c6405a11b5b9682c598b9a00a06082a8648ce3d030107a144034200048a7b68927b6e9b65507e88469514411b3e1a760666006c7f014ec185884ea2210fb93453a550c775079f2f837bd4cd33cd5965b22c306e97d915e02361770c9f")
            when x509.parse_ec_private_key(ec_sec1) is {
                Result.ok(value: sec) => { testing.equal(ecdsa.marshal_public_key(sec.public_key).length(), 65, "sec1 pub len") }
                Result.error(problem: e) => { testing.fail("ec sec1: " + e.message) }
            }
            print("step rsa pkcs1")
    let rsa_pkcs1 = from_hex("308204a20201000282010100dad20ae852c8b0b7a34c7494d5c9b1045d57f8e35367ed706ee6cf7c624e7c91731d8e85a9fab3ac4cb62dacc275bacee0e3253722c3da9779d9f3bc611910f8946531d42ba5640c951fa114491019f9740cc976d71a518177b95cce9461bcbbc69e95913707970ba87ecf5a37c97286ab52836efdbd2c5e585e5236cb17192de6ca8245ca2bbaed2abb443012b18d63ee707c7eebca831b498217d8d26f184a54c34075f3741928e7065225be3717cc921f36b8ba943959af2046f2890fd3720cbe26c3c996813cd9c82be4348087d4ae823d0fde0e25f9b9a2e36e3055c8ff9b6c20a258c80ec4b303d98219ccd4b7730c968dcb5e66d286d69c74452b432b020301000102820100031de9ccdc5d0273632e941c889d0a59f3106d39a3b6ffc151bb14ea8325f60d4653fdf336741d3a0f8faabfe2b735957bcb907ca410a11cf63dde046967a77fbaf1640fcf1d587afb66cb6f1409582d5ef34dad552c094c2c4de61e052c0d39a97f19c74b3edeee6a1480549b25d1ed4c246d3dd7fc6954e0b25b3e6f8f212b28f77d62483910f04aadda1e814dcc644162d782920083d812c0f770a3db282035ed0e1b7abcbcedb333a35c2d91843cfcedf38339fc92ca798830aceb5463f87665e3e9e62bb0abfdf9998be034e166882f2a782ddc02c4b82b50dccfc9aa5d1c80e56f8bf7f65906609d507ff8de1d9a36cadf7ee3e40d6283af76f772c58102818100f1425a7ca331c61c5f788f7455f302819c8331a4bf8cf371234150a5ff7f67494bfa1fd89c7162b48450d8b2bbf7c093f67878d7750f39ecd33170a6358cc24785180becfff8f2bb32a75196e0791459294321f50fae6e916f7ea362aad7629fc907161fbb8679118608eaf1ca87ff3382ddc90e178dbec635304a9a3097e3ab02818100e830b6fff865d2fc80a0f62d910eb4013b8cca1f46f484f1f8fe38fa400049a735239dcb5131267f51c027176eedceec99332ab405d0794f6d5ece50b66d2ed2f2812270332c10db269f8b541d62be19520c0e4211a59c9b2d796458ad89e0556ff10e3a610f09d7b97d012e31008668034567444209b6a4e9d4f21a005a9e81028180578f165a0fbc5bc3265f11e94ddc41379afefe406588993da166ee0720e0333325d0e447f01732948344f8307e099fa9d394cb7e9eac65006f718d09b57b9d72e979ddb2290047cfeac550d62a27a75be89ec5af33fec18024efd80a522893519c5ae70ba33a5dac1f72131aa7bf8dbe3b2b94f17958e738f64acd7882544dbb02818014365167dceeb83c24d25e3bbf39e16f8e08867bcc88729e41c7979c29401d294215f4a18352dd000e54c4d26464ad33a96e6bd43a0158de122e4395811be60c94f1aad6cb8d95760e59ab1e4a649319cf2b9f7e1edd24d1d9568ce6af4ca64ba9aff94619b6de6b7a0928b625abdf0764e980c0cf62db14660a947cb0f532810281800c8a91c0feda0c39c791cfc0f24cb078040e6e361a6f2ac92fc892aba4f22c19f386af3a1ff2023c88b87b8e0aced7f19d96ff5cd4ba0a49a0694fae6e9a5fdeb4e23a9b9cffd50d6bb9d2284da597d73baa16334b1f3e4e2bcc61f4e64b0914fb3b0e2277640fdfa4850d60b3e3bd20c4e4363e60846c67c8c84340b1c41e03")
            when x509.parse_pkcs1_private_key(rsa_pkcs1) is {
                Result.ok(value: rk) => {
                    testing.is_true(rsa.public_key_equal(rk.public_key, rsa_public_from_cert(rc)), "pkcs1 key matches cert")
                    when rsa.sign_hash(rk, "SHA-256", bytes.from_string("x509 rsa test")) is {
                        Result.ok(value: sig) => {
                            when rsa.verify_hash(rk.public_key, "SHA-256", bytes.from_string("x509 rsa test"), sig) is {
                                Result.ok(value: u) => { }
                                Result.error(problem: e) => { testing.fail("rsa roundtrip verify: " + e.message) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("rsa pkcs1: " + e.message) }
            }
            print("step rsa pkcs8")
    let rsa_pkcs8 = from_hex("308204bc020100300d06092a864886f70d0101010500048204a6308204a20201000282010100dad20ae852c8b0b7a34c7494d5c9b1045d57f8e35367ed706ee6cf7c624e7c91731d8e85a9fab3ac4cb62dacc275bacee0e3253722c3da9779d9f3bc611910f8946531d42ba5640c951fa114491019f9740cc976d71a518177b95cce9461bcbbc69e95913707970ba87ecf5a37c97286ab52836efdbd2c5e585e5236cb17192de6ca8245ca2bbaed2abb443012b18d63ee707c7eebca831b498217d8d26f184a54c34075f3741928e7065225be3717cc921f36b8ba943959af2046f2890fd3720cbe26c3c996813cd9c82be4348087d4ae823d0fde0e25f9b9a2e36e3055c8ff9b6c20a258c80ec4b303d98219ccd4b7730c968dcb5e66d286d69c74452b432b020301000102820100031de9ccdc5d0273632e941c889d0a59f3106d39a3b6ffc151bb14ea8325f60d4653fdf336741d3a0f8faabfe2b735957bcb907ca410a11cf63dde046967a77fbaf1640fcf1d587afb66cb6f1409582d5ef34dad552c094c2c4de61e052c0d39a97f19c74b3edeee6a1480549b25d1ed4c246d3dd7fc6954e0b25b3e6f8f212b28f77d62483910f04aadda1e814dcc644162d782920083d812c0f770a3db282035ed0e1b7abcbcedb333a35c2d91843cfcedf38339fc92ca798830aceb5463f87665e3e9e62bb0abfdf9998be034e166882f2a782ddc02c4b82b50dccfc9aa5d1c80e56f8bf7f65906609d507ff8de1d9a36cadf7ee3e40d6283af76f772c58102818100f1425a7ca331c61c5f788f7455f302819c8331a4bf8cf371234150a5ff7f67494bfa1fd89c7162b48450d8b2bbf7c093f67878d7750f39ecd33170a6358cc24785180becfff8f2bb32a75196e0791459294321f50fae6e916f7ea362aad7629fc907161fbb8679118608eaf1ca87ff3382ddc90e178dbec635304a9a3097e3ab02818100e830b6fff865d2fc80a0f62d910eb4013b8cca1f46f484f1f8fe38fa400049a735239dcb5131267f51c027176eedceec99332ab405d0794f6d5ece50b66d2ed2f2812270332c10db269f8b541d62be19520c0e4211a59c9b2d796458ad89e0556ff10e3a610f09d7b97d012e31008668034567444209b6a4e9d4f21a005a9e81028180578f165a0fbc5bc3265f11e94ddc41379afefe406588993da166ee0720e0333325d0e447f01732948344f8307e099fa9d394cb7e9eac65006f718d09b57b9d72e979ddb2290047cfeac550d62a27a75be89ec5af33fec18024efd80a522893519c5ae70ba33a5dac1f72131aa7bf8dbe3b2b94f17958e738f64acd7882544dbb02818014365167dceeb83c24d25e3bbf39e16f8e08867bcc88729e41c7979c29401d294215f4a18352dd000e54c4d26464ad33a96e6bd43a0158de122e4395811be60c94f1aad6cb8d95760e59ab1e4a649319cf2b9f7e1edd24d1d9568ce6af4ca64ba9aff94619b6de6b7a0928b625abdf0764e980c0cf62db14660a947cb0f532810281800c8a91c0feda0c39c791cfc0f24cb078040e6e361a6f2ac92fc892aba4f22c19f386af3a1ff2023c88b87b8e0aced7f19d96ff5cd4ba0a49a0694fae6e9a5fdeb4e23a9b9cffd50d6bb9d2284da597d73baa16334b1f3e4e2bcc61f4e64b0914fb3b0e2277640fdfa4850d60b3e3bd20c4e4363e60846c67c8c84340b1c41e03")
            when x509.parse_pkcs8_private_key(rsa_pkcs8) is {
                Result.ok(value: r8) => { testing.equal(r8.kind, "RSA", "pkcs8 rsa kind") }
                Result.error(problem: e) => { testing.fail("rsa pkcs8: " + e.message) }
            }
            print("step ca pub")
    let ca_pub_der = from_hex("302a300506032b65700321004b6ff68ae65af4a6f13065f599b20f9483ca8743d982376031b3f6500ec853aa")
            when x509.parse_pkcs1_public_key(x509.marshal_pkcs1_public_key(rsa_public_from_cert(rc))) is {
                Result.ok(value: pk1) => { testing.is_true(rsa.public_key_equal(pk1, rsa_public_from_cert(rc)), "pkcs1 pub roundtrip") }
                Result.error(problem: e) => { testing.fail("pkcs1 pub: " + e.message) }
            }
            print("step pem")
            let pem_text = "-----BEGIN CERTIFICATE-----\nMIIBozCCAVWgAwIBAgICEjQwBQYDK2VwMDYxEjAQBgNVBAMMCVRlc3QgUm9vdDET\nMBEGA1UECgwKWCBUZXN0IE9yZzELMAkGA1UEBhMCVVMwHhcNMjYwMTAxMDAwMDAw\nWhcNMjcwMTAxMDAwMDAwWjA9MRkwFwYDVQQDDBBsZWFmLmV4YW1wbGUuY29tMRMw\nEQYDVQQKDApYIFRlc3QgT3JnMQswCQYDVQQGEwJVUzBZMBMGByqGSM49AgEGCCqG\nSM49AwEHA0IABIp7aJJ7bptlUH6IRpUUQRs+GnYGZgBsfwFOwYWITqIhD7k0U6VQ\nx3UHny+De9TNM81ZZbIsMG6X2RXgI2F3DJ+jUTBPMC8GA1UdEQQoMCaCEGxlYWYu\nZXhhbXBsZS5jb22CEioud2lsZC5leGFtcGxlLmNvbTAMBgNVHRMBAf8EAjAAMA4G\nA1UdDwEB/wQEAwIFoDAFBgMrZXADQQAsHr6XOOD7mM8qUozqzi+5Ddf8Pde2D35R\nUcQmfrE6iPnYcmdU6LSCs9mMnVgSaicTJahsgSvyA8+gN/EczOYL\n-----END CERTIFICATE-----\n-----BEGIN CERTIFICATE-----\nMIIBTDCB/6ADAgECAgEBMAUGAytlcDA2MRIwEAYDVQQDDAlUZXN0IFJvb3QxEzAR\nBgNVBAoMClggVGVzdCBPcmcxCzAJBgNVBAYTAlVTMB4XDTI2MDEwMTAwMDAwMFoX\nDTM1MTIzMDAwMDAwMFowNjESMBAGA1UEAwwJVGVzdCBSb290MRMwEQYDVQQKDApY\nIFRlc3QgT3JnMQswCQYDVQQGEwJVUzAqMAUGAytlcAMhAEtv9ormWvSm8TBl9Zmy\nD5SDyodD2YI3YDGz9lAOyFOqozIwMDAPBgNVHRMBAf8EBTADAQH/MB0GA1UdDgQW\nBBSlfFwv979tLj6ML4/ofVMJHPgOjjAFBgMrZXADQQAXdCBdLeuOOXwpx28JIzOn\nJ3Us0HcCf9RKRSOxpTDH6M3Hqr6IfgaJ8v5TVRxuEU4b79FOdPDz7AcuFj1UjuIJ\n-----END CERTIFICATE-----\n"
            let mut_pool2 = x509.new_cert_pool()
            testing.equal(x509.cert_pool_append_certs_from_pem(mut_pool2, pem_text), 2, "pem pool count")
            testing.equal(mut_pool2.certs.length(), 2, "pem pool len")
            when x509.pem_decode(pem_text) is {
                Result.ok(value: block) => { testing.equal(block.type_name, "CERTIFICATE", "pem type") }
                Result.error(problem: e) => { testing.fail("pem decode: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("rsa cert parse: " + e.message) }
    }
    print("x509 ok")
}

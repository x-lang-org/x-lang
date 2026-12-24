import bytes
import ecdsa
import elliptic
import rsa
import errors
import hex
import bigint
import crypto
import sha3
import testing

function from_hex(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: b) => { return b }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return bytes.new()
}

function hex_big(text: string) -> BigInt {
    when bigint.parse_base(text, 16) is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return bigint.from_integer(0)
}

function main() {
    let empty = bytes.new()
    when sha3.shake128(empty, 32) is {
        Result.ok(value: v) => { testing.equal(hex.encode(v), "7f9c2ba4e88f827d616045507605853ed73b8093f6efbc88eb1a6eacfa66ef26", "shake128 empty") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sha3.shake256(empty, 64) is {
        Result.ok(value: v) => { testing.equal(hex.encode(v), "46b9dd2b0ba88d13233b3feb743eeb243fcd52ea62b81b82b50c27646ed5762fd75dc4ddd8c0f200cb05019d67b592f6fc821c49479ab48640292eacb3b7c4be", "shake256 empty") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sha3.shake128(from_hex("00010203"), 32) is {
        Result.ok(value: v) => { testing.equal(hex.encode(v), "0b0cc28e60e37698b411234b1158a5d42636440432a28e8b8df5be04208878f9", "shake128 input") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sha3.cshake128(from_hex("00010203"), 32, empty, bytes.from_string("Email Signature")) is {
        Result.ok(value: v) => { testing.equal(hex.encode(v), "c1c36925b6409a04f1b504fcbca9d82b4017277cb5ed2b2065fc1d3814d5aaf5", "cshake128 vector") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(sha3.shake128(empty, -1), ErrorKind.invalid_input))
    // NIST P-256 ECDSA interoperability vector (generated with Python cryptography).
    let curve = elliptic.p256()
    let d_hex = "44b84e9d1d4eb37d4f37b53e7264fb8d6bcc621681a8cae223854a1d2c523977"
    let pub_hex = "0431a6fa8e765ed6b43971393021437a6ca4224155a7616a3d7a9b1c75a9575bc4530cd4bb16a92c71e31418a41322cbbc3245d90165761740f72223855894b563"
    let msg = from_hex("68656c6c6f2078206563647361")
    let der_sig = from_hex("3044022008400a90e3cf6962c4aca580d73f003485314d2250c79a33d98c6c0fba9bb40f02205456bc206f5065f7f6c7550b25fb000da3783ab1a692e66ca1faa41a843fa5e6")
    when ecdsa.private_key_from_bytes(curve, from_hex(d_hex)) is {
        Result.ok(value: private) => {
            testing.equal(hex.encode(ecdsa.marshal_public_key(private.public_key)), pub_hex, "ecdsa public key")
            testing.is_true(ecdsa.verify_asn1(private.public_key, msg, der_sig), "ecdsa verify external signature")
            when ecdsa.sign_asn1(private, msg) is {
                Result.ok(value: our_sig) => {
                    testing.is_true(ecdsa.verify_asn1(private.public_key, msg, our_sig), "ecdsa self verify")
                    print("OURSIG=" + hex.encode(our_sig))
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let mutable bad = bytes.copy(der_sig)
            bytes.set(bad, bytes.length(bad) - 1, (_runtime_bytes_get(bad, bytes.length(bad) - 1) ^ 1) & 255)
            testing.is_false(ecdsa.verify_asn1(private.public_key, msg, bad), "ecdsa reject tampered")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // RSA PKCS#1 v1.5 interoperability vector (Python cryptography, 2048-bit).
    let n_val = hex_big("924a382381f65538e746278f53654cb017fdf00b6c016db17718cd26367437ed09c0fcc6a6e92149a94d13ec61cb783a69fa66a67ec18b5d9d3352ca055a8f21a87f06d0028b26ee61db292e8ab7439e495b7029bb9de823a731c2f9feee10774aa49598f6a30ddeb12d07d75496742d1b0062763870dcbb9ac2da205d9b8850224fc011992279479c20095ff564a12028db26d6f450d4f07b9427016623bcf06959ee31f5c1dd98c44c11bb15fb18bf2cfa2c443fcc836ce3c27afe3a3a947a552cac189e4d773458b306f4b57a52576fa16326f16c59165ddb9844dc0bb5ee0c25523a8c12fd4c19379de822dd78f7d03f51a55109145d71e33a5e5b0bcd9f")
    let pub = rsa.public_key(n_val, bigint.from_integer(65537))
    let priv = rsa.private_key(pub, hex_big("19a016a561a69cd712ec1f11e431e275163ecd45b2edad2161135f1c4a7da12e4c7f19c8528493e82b57ed1d8323f933824cf29e47a5ef9bbe65b722dc3d38c55496abc2d42f3bea9609a5f519277118d110cb5d04186d0991c80db76d0896a9ced175c30db11244e81453434cf5edf3d8bf008064f2a037dcac3539662c507c351816ad889d15eb5aece822a1638875508e360795305c52ad240255043c2f1befede76c0457aeddb569f2cd71f7ee3da83edee19fb8905200766e6d72cfe3aa2029a2a108a6440989e911c30e978a30f75249dee4e5f4bef931551a9d06ee86c35ae279634b97118529d05812bd0160b19ca10ad6c7e1e58f8376b20a45b1d"), bigint.from_integer(0), bigint.from_integer(0))
    testing.equal(rsa.size(pub), 256, "rsa key size")
    when rsa.verify_pkcs1v15(pub, "SHA-256", crypto.sha256(from_hex("68656c6c6f207820727361")), from_hex("0e2db1121bf7814ec9073105180c2e1a1d4c7706f744dceaee85a5ba258db5c7215637d8e2add1f7a4e9a9136441acea67cefdd013ef634d490918b32080aa071459e4b3ccbb978dc31aacd363f4463fad6bb325e8fb51919984ac2f3e5b47015a80e0babbe51303be5b47e8b6e55c58c29d768aacf9cfdf2860262c8b457acef1a9fc8336b2141a78ff327aa1608145b589b84ff70d3a1f541c2db24ad4ec48aa986987c39aad91c7443209c1ed2fd234a02c611885926c1259478c876a6642e0d314c94b6f5691a910979454161eab5c8a28955639447324b6834ac3e09ed324a5b561d2519098c50f3c7d574e945bd8a755219f37945767c8d095439bf359")) is {
        Result.ok(value: u) => { }
        Result.error(problem: er) => { testing.fail("rsa verify failed: " + er.message) }
    }
    when rsa.verify_hash(pub, "SHA-256", from_hex("68656c6c6f207820727361"), from_hex("0e2db1121bf7814ec9073105180c2e1a1d4c7706f744dceaee85a5ba258db5c7215637d8e2add1f7a4e9a9136441acea67cefdd013ef634d490918b32080aa071459e4b3ccbb978dc31aacd363f4463fad6bb325e8fb51919984ac2f3e5b47015a80e0babbe51303be5b47e8b6e55c58c29d768aacf9cfdf2860262c8b457acef1a9fc8336b2141a78ff327aa1608145b589b84ff70d3a1f541c2db24ad4ec48aa986987c39aad91c7443209c1ed2fd234a02c611885926c1259478c876a6642e0d314c94b6f5691a910979454161eab5c8a28955639447324b6834ac3e09ed324a5b561d2519098c50f3c7d574e945bd8a755219f37945767c8d095439bf359")) is {
        Result.ok(value: u2) => { }
        Result.error(problem: er) => { testing.fail("rsa verify hash failed: " + er.message) }
    }
    when rsa.decrypt_pkcs1v15(priv, from_hex("20a629e532b0e54237b6d06be92455914eeb257efa1029a9560c770e8124eb147a73d67e37acb2ab53cef764344538c939dd6fc6d124a5533b16af893b3e754c059b1f84a95d9dbcad2a2e3e4f472abbb8f8aac51e4edf4b5d58775fcfc060bc2af6e8a4d1915df776c4261d1ad5175e075582f86fb2c72aa236f93740784ccc6538f84de96831125a44db837bb95a621d78ddc37c024887817b1af34b812d255ccf8f72ede496cdaf6c666719e3adfa1c630f412ea8b4e9fd600ed18da5b1c7551bd586dc61c1cd689ce9fe314733ff110300d4801e03afec216f2d1ae9aa1665b0032b6472827820eed9045a1b14734d13815d800f08836b114dc014d706f2")) is {
        Result.ok(value: plain) => { testing.equal(hex.encode(plain), hex.encode(bytes.from_string("secret rsa")), "rsa decrypt") }
        Result.error(problem: er) => { testing.fail("rsa decrypt failed: " + er.message) }
    }
    when rsa.sign_hash(priv, "SHA-256", bytes.from_string("x rsa sign")) is {
        Result.ok(value: our_sig) => { print("RSASIG=" + hex.encode(our_sig)) }
        Result.error(problem: er) => { testing.fail(er.message) }
    }
    print("crypto extras ok")
}

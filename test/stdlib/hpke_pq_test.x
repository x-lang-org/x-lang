import bytes
import crypto
import ecdh
import hex
import hpke
import testing

function from_hex(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return bytes.new()
}

function get_kem(id: integer) -> HpkeKEM {
    let res = hpke.new_kem(id)
    let mutable kem = hpke.mlkem768()
    when res is {
        Result.ok(value: k) => { kem = k }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return kem
}

function get_kdf(id: integer) -> HpkeKDF {
    let res = hpke.new_kdf(id)
    let mutable kdf = hpke.hkdfsha256()
    when res is {
        Result.ok(value: k) => { kdf = k }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return kdf
}

function get_aead(id: integer) -> HpkeAEAD {
    let res = hpke.new_aead(id)
    let mutable aead = hpke.aes128gcm()
    when res is {
        Result.ok(value: a) => { aead = a }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return aead
}

function check_derived(kem_id: integer, ikm_r_hex: string, sk_hex: string, pk_sha: string) {
    let kem = get_kem(kem_id)
    let dk_res = hpke.kem_derive_key_pair(kem, from_hex(ikm_r_hex))
    when dk_res is {
        Result.ok(value: dk) => {
            testing.equal(hex.encode(hpke.private_key_bytes(dk)), sk_hex, "derived private key bytes")
            let pk = hpke.private_key_public_key(dk)
            let pk_bytes = hpke.public_key_bytes(pk)
            testing.equal(hex.encode(crypto.sha256(pk_bytes)), pk_sha, "derived public key hash")
            let parsed = hpke.kem_new_public_key(kem, pk_bytes)
            when parsed is {
                Result.ok(value: p2) => { testing.equal(bytes.equal(hpke.public_key_bytes(p2), pk_bytes), true, "public key roundtrip") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function check_decap(kem_id: integer, sk_hex: string, enc_hex: string, ss_hex: string) {
    let kem = get_kem(kem_id)
    let priv_res = hpke.kem_new_private_key(kem, from_hex(sk_hex))
    let mutable priv = HpkePrivateKey(kem: kem, raw: bytes.new(), public: HpkePublicKey(kem: kem, raw: bytes.new()), pq_seed: bytes.new(), curve_raw: bytes.new())
    when priv_res is {
        Result.ok(value: p) => { priv = p }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let dec_res = hpke.private_key_decap(priv, from_hex(enc_hex))
    when dec_res is {
        Result.ok(value: shared) => { testing.equal(hex.encode(shared), ss_hex, "decap shared secret") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function check_roundtrip(kem_id: integer, pk_len: integer, enc_len: integer) {
    let kem = get_kem(kem_id)
    let kdf = get_kdf(0x0001)
    let aead = get_aead(0x0001)
    let dk_res = hpke.kem_generate_key(kem)
    let mutable dk = HpkePrivateKey(kem: kem, raw: bytes.new(), public: HpkePublicKey(kem: kem, raw: bytes.new()), pq_seed: bytes.new(), curve_raw: bytes.new())
    when dk_res is {
        Result.ok(value: k) => { dk = k }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let pk = hpke.private_key_public_key(dk)
    testing.equal(bytes.length(hpke.public_key_bytes(pk)), pk_len, "roundtrip public key length")
    let info = bytes.from_string("hpke pq info")
    let sender_res = hpke.new_sender(pk, kdf, aead, info)
    let mutable enc = bytes.new()
    let mutable sender = HpkeSender(ctx: HpkeContext(suite_id: bytes.new(), kem_id: 0, kdf_id: 0, aead_id: 0, key: bytes.new(), base_nonce: bytes.new(), exporter_secret: bytes.new()), seq: 0)
    when sender_res is {
        Result.ok(value: pair) => {
            let (enc_value, sender_value) = pair
            enc = enc_value
            sender = sender_value
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(bytes.length(enc), enc_len, "roundtrip enc length")
    let recipient_res = hpke.new_recipient(enc, dk, kdf, aead, info)
    let mutable recipient = HpkeRecipient(ctx: HpkeContext(suite_id: bytes.new(), kem_id: 0, kdf_id: 0, aead_id: 0, key: bytes.new(), base_nonce: bytes.new(), exporter_secret: bytes.new()), seq: 0)
    when recipient_res is {
        Result.ok(value: r) => { recipient = r }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let aad = bytes.from_string("aad")
    let pt = bytes.from_string("hello pq")
    let seal_res = hpke.sender_seal(sender, aad, pt)
    let mutable ct = bytes.new()
    when seal_res is {
        Result.ok(value: c) => { ct = c }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let open_res = hpke.recipient_open(recipient, aad, ct)
    when open_res is {
        Result.ok(value: got) => { testing.equal(bytes.equal(got, pt), true, "roundtrip plaintext") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function check_helpers() {
    let kem768 = hpke.mlkem768()
    let seed = from_hex("0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f40")
    let dk_res = hpke.kem_new_private_key(kem768, seed)
    let mutable dk = HpkePrivateKey(kem: kem768, raw: bytes.new(), public: HpkePublicKey(kem: kem768, raw: bytes.new()), pq_seed: bytes.new(), curve_raw: bytes.new())
    when dk_res is {
        Result.ok(value: k) => { dk = k }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let pk_bytes = hpke.public_key_bytes(hpke.private_key_public_key(dk))
    let pub_res = hpke.new_mlkem_public_key(pk_bytes)
    when pub_res is {
        Result.ok(value: pk) => {
            testing.equal(hpke.kem_id(hpke.public_key_kem(pk)), 0x0041, "new_mlkem_public_key kem")
            testing.equal(bytes.equal(hpke.public_key_bytes(pk), pk_bytes), true, "new_mlkem_public_key bytes")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let priv_res = hpke.new_mlkem_private_key(768, seed)
    when priv_res is {
        Result.ok(value: pk2) => {
            testing.equal(bytes.equal(hpke.public_key_bytes(hpke.private_key_public_key(pk2)), pk_bytes), true, "new_mlkem_private_key public")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let ek_gen = ecdh.generate_key(ecdh.x25519())
    let mutable eph = EcdhPrivateKey(curve: ecdh.x25519(), scalar: bytes.new(), public_key: EcdhPublicKey(curve: ecdh.x25519(), raw: bytes.new()))
    when ek_gen is {
        Result.ok(value: k) => { eph = k }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let t_pub = ecdh.private_key_public(eph)
    let hpub_res = hpke.new_hybrid_public_key(pk_bytes, t_pub)
    let mutable hpub = HpkePublicKey(kem: kem768, raw: bytes.new())
    when hpub_res is {
        Result.ok(value: p) => {
            hpub = p
            testing.equal(hpke.kem_id(hpke.public_key_kem(p)), 0x647a, "new_hybrid_public_key kem")
            testing.equal(bytes.length(hpke.public_key_bytes(p)), 1184 + 32, "new_hybrid_public_key length")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let hpriv_res = hpke.new_hybrid_private_key(seed, eph)
    let mutable hpriv = HpkePrivateKey(kem: kem768, raw: bytes.new(), public: hpub, pq_seed: bytes.new(), curve_raw: bytes.new())
    when hpriv_res is {
        Result.ok(value: p) => { hpriv = p }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let kdf = get_kdf(0x0001)
    let aead = get_aead(0x0001)
    let info = bytes.from_string("hybrid helper")
    let sender_res = hpke.new_sender(hpub, kdf, aead, info)
    let mutable enc = bytes.new()
    let mutable sender = HpkeSender(ctx: HpkeContext(suite_id: bytes.new(), kem_id: 0, kdf_id: 0, aead_id: 0, key: bytes.new(), base_nonce: bytes.new(), exporter_secret: bytes.new()), seq: 0)
    when sender_res is {
        Result.ok(value: pair) => {
            let (enc_value, sender_value) = pair
            enc = enc_value
            sender = sender_value
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let rec_res = hpke.new_recipient(enc, hpriv, kdf, aead, info)
    let mutable rec = HpkeRecipient(ctx: HpkeContext(suite_id: bytes.new(), kem_id: 0, kdf_id: 0, aead_id: 0, key: bytes.new(), base_nonce: bytes.new(), exporter_secret: bytes.new()), seq: 0)
    when rec_res is {
        Result.ok(value: r) => { rec = r }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let seal_res = hpke.sender_seal(sender, bytes.new(), bytes.from_string("helper"))
    let mutable ct = bytes.new()
    when seal_res is {
        Result.ok(value: c) => { ct = c }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let open_res = hpke.recipient_open(rec, bytes.new(), ct)
    when open_res is {
        Result.ok(value: got) => {
            when bytes.to_string(got) is {
                Result.ok(value: text) => { testing.equal(text, "helper", "hybrid helper plaintext") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function main() {
    check_derived(65, "16835630bb0fbe89f7a5605bd673559f4a665773fd52aec4ea0cd4e7509e112ee5f9bbc75753ec5e86665343136139d2e8676ccd973ccf3114732dbae7445cf0", "3530176644619eb968895c1a251e8568e063278a7d9f4314b7d0ad973be2fd0b9560e77a2ca3f07958d782cab43cbae46e16bbc90277545d333e11ddcf18df61", "b058724fd859b4dc182a1dbe76de12093c13c394a07729bf4004c7806f97ae52")
    check_decap(65, "3530176644619eb968895c1a251e8568e063278a7d9f4314b7d0ad973be2fd0b9560e77a2ca3f07958d782cab43cbae46e16bbc90277545d333e11ddcf18df61", "f208b05a0a31e7bfa386471789e63ed19c037306acd4f46fa22638a9bdd8727e95da7fcbc96e48c3c6dc056cd8305a00a5bca8a1e93a0afe2e95a96f5e11ebd5aaa6403ceabb03f7e570fdc330551d573db8e20ef9da74c43f01e3e608086c4127b9a7a21e528167ad147839ea05858f96656551fe18add75ea8c539dacb30727826a8548c2fe7cc3cbd265f3b72bc1ecbd4c708a6b42b45e1cd8a9f9703751a1de534ecdc2206e842cc28d2199def060e66ad8cf8c1b4f1bc25529779b70ad2f778634fdb6c644c5d5229059d137a263777270e0926021bda68e0da63ee55b50610de504211501225baf5e4643ef6697bb58a4fa2133f8ceb11081c93a8bc99ba2962bfd4e7d37afb09e18ddb094ca6b417dfb663fdfff5fb0aa19acb178fbaa049edab4aebb4cd6e82e79c4d7d2a3ebc30f5feb21ac9b69016ae2d86a6b1d04f81833c646a101d7c493a76452519c7a573127e0eb6f2c33e845f0480f288ccaeb8c764bfe9616f44f2ab8e2608b758d66b045bc2dab5126edce6cff0ea5b46a8cc9a914f0885a8cf661de2031faab4d8fbaff1eb957bc006944cfcd9d2aac2a3f0fd1706e00306cf75c17b264342aa7e4d3322383b3e5be0bb0ae9944e8e6c0e35b99857b60647a2f508f8c5d5ca1cc99a2809a6e0f53ffdb9b0e38a4ccabd2193dc39fca692d52ca9931e69601f3e7e481fbd996818286a28c6234942e303e37f26d61e54f76169228f1e1019cd7b8c657cdc9f0e1bfa471a3ca6b7c575fbc95612d7feb7c6f9f861377b13293eff6f271556552f79a5dccbc0a9e23f7ac877fc8d17a636d7638bc5efb2b178bec0816936d479a59f09d2095a7926af0e957e8cfaf152796ef9b94fcfa103b8bc7257137fe6b5a37fd3e7b28db71f48714650bbf12f943ba1299dfb94ce797079d9cc2c010c1793da338a2718cea6dfeb774419deeb14271f8e323e5e80b9a21a853d3b41f945207cf22f76ed906224e6c213b88182f5c3ef12f38fa9756323322cadccc5f12c2ae9f25c9971e0250b3bce5307a6d8e28e215a7199f1d6d30eb0390f3c60ce14b32f9a4f64da363173013249d827aa104e42b6036e158773c19858485ef0f4e75936c846299dcefa7103ada6d42808247d66323ae82cb0493c8752fbf9e92dd6a7158fdfaf4f1d389cdb3a20c0b98e409282a43537a6eb6dfe29afd898f2e5976f8042c166ee0f89b96905245f06bee9ee1ee8110c818d4f01e6b6ccfdf0bccf7814c26c229ef570a9f1da1003fb1ef3aaf5157872c44ba77c607635faa93ab8e0bfcd07c881792e313e37c413a94e1179cc1b3ba703835ecc16c46aeac51befe03a0c197c380c55d821071ca3c5ff5b44f1768a1c888bc9f533c054f4dccc5ab839b7b366c75f1b232d2e3223336f875f121b5031591e378690eec5fae0c96be8402a2e214bbfb6364922dc66eba8bf128b13df4b2261bcddbdd49ff79f223e5a0c0c68503f30b97f242ca4cfe769a9449188595c3ddca23080f317c638d0508474959d60c06acb6a5e34", "02a5ae918c2061093153b64a9ab0e7fd0557b83c525ae40b5105445562acf451")
    check_derived(66, "7544cdff18a3f8789f512337a27b6c68efd145a30ed3dc630f5dcc5ec6932929bce1c023147c48c954fdc213a7c9c0dd8895b8d28ec5c5e44d0b30abf9d8ca47", "f279454d08150d5bd81252001d02e1099f12fb7e9be6da2fe427bbaa2d79b0ab67306c0153c052610c4fdba3fad3435aeb1b65817d442c5c18ce07ea42440005", "045b09f696f517d228b93d275cd20b872ea30d72da15ba15fd17a7b386847d42")
    check_decap(66, "f279454d08150d5bd81252001d02e1099f12fb7e9be6da2fe427bbaa2d79b0ab67306c0153c052610c4fdba3fad3435aeb1b65817d442c5c18ce07ea42440005", "e29704446b36f5c02d8ecb2be8455ca5b7d9001bd7903fc9c048429e0fe9d9d15aaaaeea991cc9621e1101acac18b28af34df64226c1a5c0b7f26d5ea2b49fddef0b7f7262364f2c125ef297d7a66ec9a83b0f36421daca3eb525b8ba046000e9b7efe28f84f542381b692655ca3e65c2dba93795d3e1f1690f25cbe6a259917e5a9f0a729556dbf168a52296f12ede001bd48ee24107abdcdace0c10cc30b32400598f0ca10f38d5ef31d633f041b7778661b68f2a5945996e43037c8b480eef09915cfbf0ac73ac977e033135e293e30fb351e708f1207a6a4557d3006efcf15c91a3c15735dc70f0139c7ffebfa5dc80e571b08bb884424a233b61d5be2b45888a09b0a61e91e11867324586e8651166dfbe8ab865179e9eb2ff5f9591a375b6da49b614e7dadde84f62bedc588b0f9af80abb9ff0885e2819e8cbfbb7743cebeb086a53fcb646d7bce56715e7c7d0627216866ffafb80fb2ba30eefd831c5aae04be2cea479716749be3e50d10ddae80dbef3ac31975f36df700b2ed055ed36b9c1a8e988e59d52b427e27e21fef1798422df54be26cf201d36c37562cd031a358886e2212cc9112bc249d6e7769fbe3495f84433ff8ef06b33cc9f0fab46b62625eaa66c82300f4fa29b176ad76e71d7c735a2896911644c97b7844623e73172792d2fd61db3b83508f4614a4cd1f09569f2ef4b0d638aa1dac7fea128d1e0b544a3cd57acefe681e62b57de7641d500ecff2eaa34a782ffd5b174b74b15b90ada89cf1eb4c55b5676a98ec8354eb38fff7a5762bbba0b9b6683fd45e32bd0199a873766f4736a1884cdda1cd30106cab2cab691d4bddd3b87b683a98a84de8e64707d025086c36dddfcc9d02a8bc76f10dc44e832dd73986634e90345b7d6b2a9c8dd3acd18a7e5db8df2e5c3574961499a07178b634e1ebb4e4953401c51c4a8383bd699add80aa3f9de82782a78b69c3cca8bf383afbd556a9814764d088f43e98bfaf4d8e9590b07c742e12274ea9b568e854bee8e6d0f7e902a28f5b2fc72d6fd10c40e77a914829591f391c19260ae5f4e2aaa113f8fae3de4f9ce85d91eca28bc300e6504f58915eddea0a7552a5c701a90ab8dae72d990459860f3df2f4305aa60185e20e17f4173dd0749552c1a4edf0b654cd41de6c3b07bff1bc4c873f4c06506f04b1eab0f8fa5883577bfa504b3b7b9be7a1555d71d0d7660679104d3e7f84cbc1b575314df50e0050e2fd5aa9c4f571c1b2d26a41558af619e15ffcdd8e27eb5a81c474abcf118524da82c96dbb691dac5679e5821bb382708476041d87a7175bba2af8b0bbab27658ef5dcf7f242e47129e67bf5d00e7318aebb409ce4d0607136fa38e9eb2ec8f29f3b2f4ca485d19f8d55a3221bf095ea4c155856d169b744a756502ce85d8415a2b6bf1b629282bbaa75c179e63888b57460fb4c2c010bed08e42655c6709ffbc032fe9ba2532c09c64e9eae3fe47113555cabb3cebdcbc790dd1e145fdaa10932fe245e33a486465abc9e4d017f52c03e5524c7d8e2e59727fba297e3e96179d09af8d56f178ba484ad194a00c701c521c82cfca2d1461dc507d50fa2f1be73087ee594753dee96196814cfea07a49f0a445219106e9e1dfef08aff1f136c244880b793c1484c10ae852f22bce3fdca96ae4cf1d4674d6584be28e502b9cca5705e9d03dcfe1abaf8a0369bef7bbb7bd0f577f6343be4dadc159c2328c861584c88d9624b26ed5c6461a7cf20ed84a0af3475710655e7e50427b12a6d6c7a0fedc1d59ed983f29568105bc3498f4c7b5df5006679e6e753a9e8986d105edbe43402a4a6289e88f26439f9a47dd887dfa9bdd2680840700cfec8d03952afba5011a23f55d0188443479ee93b40d9e9850272c3ad46e0675a329aa6dc1c4854becbc67939cad13ff3f3832d95ca5053d5e867935cf1fc19b737bbbffae220bfbb8b6890f0541d9a6824e33f09207516659579370f5279091b802a15343ec70924bfaad3663df95bbe667270ff842233c63d79f94ff65fccbca72282d8694e72cd7fe70e40bb1adcd9188a056c81f36cc3b8c74daed3738846fcd729d9c871dbc81a06624ab589bff471afca442d8434c452853d43ad9a0d0e39413216e65ed05b7c8121f0b09abdd9d1cd5bae2816c7e1498e49eefef0c0b0ace052a192922fc8e2ab482e2e67c64db0810c5e4c68", "82e39853d199735aa5bf8fb3fbee412de8b39ae39cbad0bd7326c3cf1f6c6232")
    check_derived(80, "eeae80edb6af9026dcbd638fcef2f4a19e03ef68ed699e507780f2c7d167ca53", "dfa3a04d54a0ec2f7edec57185e3df94063855fc7af64f25b815417a2c6eb0e4", "df5a72888ef5948abfc5ede46c7fc5063208b6f065ff53f317c34044cc5b468f")
    check_decap(80, "dfa3a04d54a0ec2f7edec57185e3df94063855fc7af64f25b815417a2c6eb0e4", "ed5b96e04d48095bed5a54589775ee4979362198c7727fdcd62fbd6d0d4552aa5ae2a30283049bcbde84dd6e4c8a330bdf9ccf04190fbde2c63c0c9026740d5d00750e4c6244ac0e7b6a6edb8782f0ac040b4161d3a9f6500ffd1cfe6e93298ccaae1dc04a6519f52d96e43c4e7477cbdefdd17b65e002e2b04d1f3d5715dfa3a0014faba0eee73a2f30d9a71dfa4ef9a0a37ee45a7f67c9209efff17badd21d452bbae583b046a602614ffe168bdd8ec27048dc5d95f58f8b70134c161282816dffbf9f88db63f28b39ed958cae9b5ea26f0ee54927d1483b644f338be3cb6b20157fd4b91b4fa7266b32bacbd73e12afe877181d0123f02212902b1eb436c0970c395355ce6d92568014da811cd369ac68cb3d4be48318a2072965358bf0799f1320ee1a98268d8a5796c965bbc19d8b5ec7322e5390bd93aa85103e4dfbe35f16331afa21a128c62a0f9bdd04e321d266187413263fdc40522ca665df0272ac2a0418b692148fc3c2aa9273aaf424f9ddff17fb714e40be0595e6f3cc2d4e82732622ef545218ddbde8b902ff2df9150dd4a3d6af2300f57e9b72b6eccf95bfe26ced55081e01d4723a81abd0f00d44a40020d85d9c7c73ad4b129f7ebbba4d6c57e6251c58e824b47624e2e2a78c734cf21e76f0d7faaceba8b7b1ad1d663d8edc09b20d475fe79c6947f6a56fa371bb0c80625ba85fe475812137e216709fe99bb1a8d63ea38b34c89c1bde2b8685b146bf185537e53df86bae6dad3950fc946fd47893f48fdd1066a5fef1aeeb75144f0966717e12b092fd96a30503d7ffb84d1125bfb6422f296c1ef82701e5cca93a79a440a4b29a9de5961b582237fb7d71e5380df2bb8861c5dc2c6bead3ba60a35f6104bb50481e1436cac2828798011b9ba20a39017576be7a49559a3eb9b1212bfede28f72beffe5b40254df490ce0cbcc9110159d24cbe6b48227c5d0bc91c70d7f5204693122d06abee77b99fce86e12c51e6a460d5b47a0f19dfc5e0b6fbdb454abd151efbea1bc514074405497308a7278da302e9f64b033f78df23a31ecf071bf1f9cb30d9a7ea1cc87dd0066f3c1aaa0222caa580f8333ddffbdcb795da1869882ba55497b33ea610e38031de9923e1ef1f2cd48af494507a7765c7e67734e81a4d3683823dc7d15e8364280f255b8bdc7972c6d5f1385d11ea8bd5d7225fc5987a3a6d65bcd20b5334fb7036785950dda89bbcfd337ac286d87bf5447f3c7d16930a07995236970a65acb5c0cb56cb6294046296711b7bf3d7c1d40d26efb9550a50d653cea6844caf567dde9e78786b91a21eca728ef80f4b066962edd50144f2a0e7f7a36934a6ad42ccb51bfe75c66839af77456a126d71f09b40640fbc3eca319b16c525f422fefc83e4a2c9c2ae18f1c967a77660dc3acb57bc12e1f6692fdf1ee034fe8e0f5808143c4f342c5e6a37c520dc3a4c14e77ffe260e1027ec91bb4682417cfcd505b5c45e01e1532e8925eeeaa48ab5fd80e28dad7034aab8afdf96c6234842aca004f0aced6022c4e2f067b928d4908de20aa3f2d14307bacc6ec685b026858d06f5e98da3f120d5e8ab830248c49c3c4a4f0830298100999cbae5419d5ef0e557f0", "3688931682c215e9e06ad620eba7faa70dd0d38081b4ea3d5b636ee062578991")
    check_derived(25722, "0379761fa4f6869592b0d1f9a71eb92b122dc030a7a8858132109f6b1a4bbde4", "b3f98b03126a431ccecc62ae0f68e102c2d8e1cc7b21ba85d821d8e31761e0f8", "120b60e0ae3c00c1c9def1c61aeb12de710bfa49646ae6f99a7e564b25ace493")
    check_decap(25722, "b3f98b03126a431ccecc62ae0f68e102c2d8e1cc7b21ba85d821d8e31761e0f8", "b440cb006466e8ee9d161b371b6fa1ec419d6a7589492378dc678fedbcf9e7debfb47f7e0b5368b0e77ef5b5866686b65231dbd1c1a42e0af9b0abb06c795a1af0734b450dbb60fe0486b1497d7b09d0c46617a40c5f8c8ab51c2e8e1f48023f73b7c4716bba2e905d5fb42c3dedff166553ecf033305a57bf436317e6513deea2f65537065bb5d82dc4b8a965c3e939b910dc6b027e01673a6e1399b93976292ef9fd81120ef2f6c47d94a1c77d9fe16ba7107a8a6a4ce9ce0d302847d602167de077e17dbb7e0154202f76c381c4b6d8bca51680dab4dbf373da8f09aa23d2174fb36681ce42108f7baadcb35626baf30a416bd79b3e249585079c277b79b7b31108ef061f25b5d4e548f6f5cc3d4c24fa0f1716843bb63ad00a78f37d2e2b81517810abe9853829bed7b3ba309ad697d8a5f66af4dd237c25725e9c6263744bf8641d475d4792ab0535d2b4fdfcf0c5d95118f5779521023016d49751794a1ce66f2a652436843978937562a4a5e8628d2b720890d7f3b21c151399ba7db03cd15516c6a94b84f6d01a37ba92cc7ac6c480dc9f67c3a066378180bcd2922d3f5c65d69fd0b96aadc055d6b05ebb1105acc609f200e0c945a10e4e11371e23369de2069ccd7175a652c3cd09eb7f17c9b65b4aa79b26468f9b21f8c0aa8f7471d5cfbf3697d3eedea9351597ce981e7cf745c2950070c1f82f132b48584d03ba1262cb856ff6b5ae25992df8612d24f068b4325d3360673ed3ef6e2a57de297d5482c5cc355bc07f1d975fc6d60cd7109bf5a77a0ff7b2c5d9f4a276d30cb49da48b8b90b644b15a5b68fcc67c25f09a8e567cbe4fa2e2ba11c02993e9e9b4116a7c60da64a71932800aec2fb4d2eceef57c6fc2308f3adcd9b46a28748516284bdb4b3a36851512c5e0e6ed37ef5f00b07dc3c42667cf95cad764e47f48a994d17c103f8225755c76008013897c03c31043df0eb39a603e09caeaa41ae24488fe96e4d83b4ae5481045f4a7cfd7c80b31ce9eeb8fdecd34be1245f368ab5a3215cbcdfbe0529e1fbc4ba0041cfaba09836c25dd6219e75fbc6f143e74d686ecd9e1a416881bc21a9129fb865e82332985798f701f7952c4e69e7b4e6bd03bffdc0c65e2a2fde89f73b8659fd2cc7dfb070d3e95581d1bc587a2d9c4bf142fdc1f20856d3cfb64d35744ee279b829184723221e9fb19f012ab99c4bb1a904a116727b667c5a11a0e11f3e31682b0c114345ecc3ee153bccd884654bd5a8a023aa3db878148736f6a090f92785423a9ba2b037b3b90ee91657ba48a125360dae75a6fddfea406ca823a5e4fbb54aa8909fbd85d95d2ed256ed5d6a9194fad0d81a44d3172abf6b90cecd1ed2080762d670db4d3437ef8e9e7d39db4b4215c33f8d19240ed4bf2de8b1076b345707043a735bf9e96e16c8b670cf2df0ce8db638c7d84a13ee7b35266c7f0e60d2cb2e5734e9d646a871d0dfd8b4ee5f825bf799a1251ed21e54510e9c605bc83a0bd9673aee80e8d064a95c3c3151ffd27608173637fb9de30b3c02d96eecac05dbf7c2fbc98b4a1f6972ce928322a22e2b75c", "b90cf181d95351d1091569487caaf6c3434eeb181a2c4c04631980ce139afa67")
    check_derived(81, "0ac1e0b6b264f0de171b33b9fea8b6695c06f46bd5f838fa29cbcae1c6ce1119", "f1f10a30f20972ad29572652176e80ee17d2bd8a259e2b194eb05b8171a7f791", "b87fb8b7fe25f4b92469bbe8f6093dda950a7a22c524ada72e927e5fa9211886")
    check_decap(81, "f1f10a30f20972ad29572652176e80ee17d2bd8a259e2b194eb05b8171a7f791", "3c7ac781a006bca477854486be194790689fe87d95dc180ccbee287619d392f840faa8b3ef5ae177021049e2f7beb266ba6319b1019cf93b7693afde54ade2f9b6d5db36d98468322af21bdd0696a8f4ef0dfc0d234712c10626e251b2bd61c75682e83a79c0a16ccfe9405ee8423fa8feb6008dbe9b2c0ef8a990bc15f6e5f9be700f3fede382ca07302dba47d2a41f5495feca52fc0ec62d56e44f7b9765fb57e8c575c477da4be0743268d7c8cff1e5d10d3b5a6af2219d447cfcd7c1a818fda687873ca98811c6552d2d5ba3e0ceed24081516826aa35b0fd77b05563e318e1c2919f0f458850c6747d6f7ccb86cf7dee21ecf003bb7753ad345d98c2bfa1f2895208c2e2513fac654e5b012f2b62606fe1894feda99f55295a9f581ada452385e76fc78585e432284e4374d4472454dd68e14dad147592979b69c200c7eb7e4fda53d65d7c90463ed18782dfb592d897abdae12f0bae774aabbf89fdff8bdd9b6ae2767a97c6c8d6cc19612de4336b8012b50b7030b31cbfa5809404601aa98096f2b8b2512b0cab87bc8d261f83e0fd4a40dcd0258771d2484da0eda3e60cc834ce92a5bfd63eada6a9d0ea43df9f4740abcebc3999b3f900197e119640a86d8aa5b31e863b5b0c92fca9b7c9a537dc493a70a8f19983eafb25efa03560dc64ee7860b789a8bbb21c7e5f665be4b33405943fe0c573205062aa83aa8495d603c3316aab816dc7c1e6185e5a1999673f461322898b54159d8b0454767aba6bc020b914494b615a3a3c083d4d1ab568a635f7e3b67ecb7ed92a73c5026b218a1822487f30da0fa16885abf2af973a696cb7a46b0bbdb9c8e045e06fc81bb64464c50d1dca71f3dbebd191806194c690f2c16754248580373ba230da2e09d4a8bc5f886b0a53a1c653dce64d3c02a962c5a8e929bcbfce673ad2428718e2564655deae6cae4e65b235c29e9ed615e8d4cbfbc3412ebd5cfb8b90fea91d96b355a1037602a30161dd9c8374b2a986fa4482991c1f33d02d505be3d496e797c2cacc5e0587f3ee5c0241f430a9a0d2031373faa21533e34e03f230326f092604b62eb024e94fbb503df15ae9435f8134cc67c970204479a140040b461badf393e8d77c1a7562628df44f5f9f0e3b182307132764ae475b37cd3ee8e313b9630418c522bef06ea7643ccc5c00211073335fdbc084e3d5a142962f1bca66c0f638f6d13a580e66fb878782a8540b28fca9fb57300ea4ae561be3a2c95bebd51a7777545df8b93aed396e70135048e0a8bc962993064a8a3b8bda7d193dd7540c05841a8e3615d081e2dcdc26278baada99d3e128aa94d1a99ce3c4c8e483e250409dfd8a41044db77647921dc2ce00edb27f5291ca273b82caae2abe8bfe290e7fa087f7b7094faf32b3b6fcdbca61d8902104e1c19f2d92e912cad7129c1d42936afa10f54b39a7d0db3c67f7bf365b417cd2d8bf749d022bcec9a6592db43b06b28da0516e97b7ee7dd0cd9896a4030ecc77c4cccc8990d97514b43f132a5f8654f41599ac1004ce6e7a27831b1bc816ec4184bb6e023c12c88e181cd216670dd9aa779474d1b533d9908492922ca7ad778eb27c009304abb6e9ce85d3aabc5a523729201954f05c5316fc530ee69bd502d428d76ed838705660cecf87ae7d0aba0f348270c2d77f5c16a5dce9dd69adb27fb8a0c4dc988de3002b3e6df34ca9674dce43d3654dbb5bf8d727f500729a7ba8c1dd65e9e8251c8aca6de2b7027f751735f63bfc356054ac989d05f13f93a298fcbabe0ea42b2f35c53d724fb35163557e1da76d67acbd39821550f1d6289c6dec1a7040af912ce34b80e16bdcefc0f65ec6451b65c8a971c78ac6a9df6c2c6c2bf542ae72038b43aa481ba99c47cdfd35d03f1119ae4a3933221ec8303fa7450fa7b27a69b5f2f2636776757d9cf02a167e387ae0916ab2323bf4a9468db125a88e47938d8d864ec556a2752345cd17ba7f6bfd5ec2d47bc598d9b4771b0f5b6cad502e65954b498d3afe51e541c50f3bc3a0a728d97f3398af83ed707500f8441127d34a724317ed87ec6d47cbef9f6cde81b098181e2ef4bfe5ba7476d604bc05c98c3dc0ec6866ab5fc749552446028f630edcc49b1f24adf18f80f9b8f295c96c29004b856754d1f585162033216df34e926fe59e1350123f429f9d6d42e62b1279c409ddc7aca7f6774dd0464ccf6e1afab9943a483a6ea316f4b81a1ea11a3c1630c7cc22996bd975f0e870ef7a946da29c92e815ef004db3cf45eac7dcc4f3b52364e37ee2e09ec90a7022f709f18039f119140e02e919894a96a74f2a8c1c885c66c424ad6f81263791a", "295f5c336824d9726e2d92b0f6c4bbc689038071ac6a61bd9427d6779e5ef3f6")
    check_roundtrip(0x0041, 1184, 1088)
    check_roundtrip(0x0042, 1568, 1568)
    check_roundtrip(0x647a, 1216, 1120)
    check_roundtrip(0x0050, 1249, 1153)
    check_roundtrip(0x0051, 1665, 1665)
    check_helpers()
    print("hpke pq ok")
}

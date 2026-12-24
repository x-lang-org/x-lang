import bytes
import crypto
import hex
import mlkem
import testing

function byte_at(data: Bytes, index: integer) -> integer {
    let got = bytes.get(data, index)
    when got is {
        Option.some(value: v) => { return v }
        Option.none => { return 0 }
    }
    return 0
}

function set_byte(data: Bytes, index: integer, value: integer) {
    bytes.set(data, index, value)
}

function from_hex(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return bytes.new()
}

function test_reference_vectors() {
    // Reference public keys and ciphertexts from OpenSSL 3.6 via Python
    // cryptography for seed (i*7+3)&255, i=0..63.
    let seed = seed64()
    let dk768_result = mlkem.new_decapsulation_key768(seed)
    let mutable dk768 = MlkemDecapsulationKey768(state: MlkemPrivState(seed: bytes.new(), z: bytes.new(), s_hat: [], pub: MlkemPubState(ek: bytes.new(), t_hat: [], a: [], rho: bytes.new(), h: bytes.new())))
    when dk768_result is {
        Result.ok(value: k) => { dk768 = k }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let ek768 = mlkem.decapsulation_key768_encapsulation_key(dk768)
    let ek768_bytes = mlkem.encapsulation_key768_bytes(ek768)
    testing.equal(hex.encode(crypto.sha256(ek768_bytes)), "206c5fecc20b8f890f6954a9f5cfbfa83bb649cd97efa8df5688f0fd8c8f8b5f", "768 ek matches reference")
    let ct768 = from_hex("a10c4b439145d292c552ab0ffa4e8b329ad34f26a2e5d9945c5d2e8cac5804a8ccdccc3f7facbd05814446efb06df606fec456801cdd8661622178bb064465cba87ff10fe2339f49bd0c774b2fbce2e93c4189d46fa9d54b4d6a920c086c05ef8b59c3a42e94ba8b900d5998c333eac053494adf56384909e5c0385f0c7ca9e5bb4ebdc98bd6be59267e06fc2d4c3c11f38135f6523e1f1529a020a7b6f1b38ab14d16d768ac82382fbf94ac8d4e88835eb203f405f79e9e0a53e0f713ecabdeb5eb8e5132997dbc991042945736c46ec0ee44084024fc24c37ed9315c6c2441b98d1ad5b9a9899b339676fb963990bf595c15a4e8a4ab6fc561f0f766d0a67c8ba65c0cefd8e6c51763d4ae1f0d207a8e98be9b0766d8c6de86a4037309c1cf6a6af8c6c57d6c96e71af60606ec2cbfea9ebb00b9bf8debf56ea92320505ddc4473baab76e74f31c492384d1e9d089f1bf314234b9520f2b76a5c2b4c561ce1aab3b391e4ef62626300ff1fe62b44958b4dc38956e3d0a99b55bcf3bc8df017e079c5d5f4373835aa94123659a32c1b2262671693e8ab2ad0d73f521910b9db6c168f8344aef09e85c74593853f1a3c718629f99a885a651d84d15c4b7d620a2e40d245187f9c9e243d028371029910932b0d4c4735704589cbd57c772c82f135f9629077e47ea62888d3a01f6eedad8d0b140fc4fbfd3fbba0d1ffe0a0a594a427b8f9f0a803914bf0dac2adbea099a8a67c5b6cb9faf936e27c5415cebbf5dcfc76a2c5836c2c6c22f89aec277f6f970533f122ad6a0d2022f601d2b1a0b1ff421af353a7854d44906203f074cad6b617371d75e602117d829a77ee080d7baca1de40daac1ae2f030c0d675b0d83f451b122245ec4ed4db0d99a3971b51a3db120ea7e455796ec026063009c3f43609001deab6e3da3fab942ecf5cdde3263aa3245b434239d2ca4754d435c49c036ade0d64f6792e9eb53c3b5bf8ed8b3060193c49bc50ab1d8acf0b289f0caec56647745be9cb4d005b7eec1da3195b25a4f7bde1cae61b165145295fcdb302ef48c54cd332897ca8416a0fe4d8eac059e6311389f3fc6aa5fc4748c951ff1c6c68e3c3761396fab665383b0869a4f10555b85f961f9b19afc119c9b5b2efae7a8f068acb1ad839f886dbbcfd00f2afc0078b214ccd1407cbdfe2cff0d541782eae776d999d7cd73c8f2cb34c5e172be2d3133dd607276ff318c8dbf43a102960a7827e10845c4e3734e6542a4ec4b23124d9ca33f975b9971c6618cf7c4e8039b3963f1ad442850769a229c7b7e1ff3d0e6025e5281c3837c097d3a6e01c98f75bfc12cb3fbdad732a413298664f21015f3ad15a2c54e4ee717b15ffb20889028946ddabc9416132a54a1035aef39569b30662887992bff5dbb675decdd316715e4f4a59595cc778e2f68531bbdc5c717ad12d70bde40fb8df765c906a224a76578856ddecf5f233e685bb81ef687d4385f184139ad9177bbe6026dd4f5dc257e9e044ad52609cf105ddf6d5a530208a")
    let dec768 = mlkem.decapsulation_key768_decapsulate(dk768, ct768)
    when dec768 is {
        Result.ok(value: shared) => {
            testing.equal(hex.encode(shared), "63b86cdef38dad78dc8a3d9243931bc8bd7953c4f6e841432e419111728199de", "768 decaps matches reference")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    let dk1024_result = mlkem.new_decapsulation_key1024(seed)
    let mutable dk1024 = MlkemDecapsulationKey1024(state: MlkemPrivState(seed: bytes.new(), z: bytes.new(), s_hat: [], pub: MlkemPubState(ek: bytes.new(), t_hat: [], a: [], rho: bytes.new(), h: bytes.new())))
    when dk1024_result is {
        Result.ok(value: k) => { dk1024 = k }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let ek1024 = mlkem.decapsulation_key1024_encapsulation_key(dk1024)
    let ek1024_bytes = mlkem.encapsulation_key1024_bytes(ek1024)
    testing.equal(hex.encode(crypto.sha256(ek1024_bytes)), "71f4ab9675c0ec887309db0112b7399947cf5c08fdb1c235e9d3285ce35346c6", "1024 ek matches reference")
    let ct1024 = from_hex("6e1b23d4ea8a528475dc0867ec2a0ff919f325bad379f21eaf5f2054d9bcdf665ab695c90b8f803ba3d58e28af7a5535566ab5049b93a748ed0110af944e389f41b856459e4c2fc274f8f69497d9f196525e6c73634b86d2fe9fd42d52bed2fe24bec0a8f2430fa107e309c371e74ad298a3dca593fabea24e91303efad2edd98c3961ecbf876c047e227e6082b02e80b25d349dbd1032c386c5e55adff130ddb5b25762ca9e97e976ad2cc96219142d7bb1be97b1b7a7b141a192ed484b6a574c808ed1e013a957b25a2abefdf4cb6fd6ccb033760de63a2dff6a85aa1b5ba590b589e9b0803eb018ea66aa4f60f4bc9292a0ee9ca567186f562fb69002f28053899f197af30b139dc221272087c2d601a05dc3549bef2b81db167e24d23db9ba79340640f2f8b16e742eafdef1c3997b7a2ff2f58a52906acb5d67e2be374070d5b0e01bcac43ea766d000cfd367fe23c6c8fe3ff5f1ff17cd15c27893d9f164788a8d408b4751d380c531dd7ee5ad064813a80085e9418eeed418e0bfda884959d8b0e0d77bab7013db9cc02905dabcb967d5fc593eb06f5cb6bfa38cdf0413af8977fe9461e9d7b08552e07939f4e5b10ad2db22d754ecc98663b62a8db9428e14d364d2e6a23ce9b98ed725e5fcd3c885b351e6b5dc03492c7e37a762f42048fb93cfe26ef2e97b792ea35b490fea500139616ba7ac5081bd9bee2ea9fec484f5dd33dc2f965126656a27028a7cf8bf4b84222e8e9688e3496054a226dca783e49e7b54c755d4f3a7105f29de492edcc8cd49ea7a2fc5fb729a87bd6577b1209b5d411b31129ef4ab4ae78e00fe081ac11f3b80e570b7df3c61de2650a63c434d7125d5c167cc1dad74ca232dded726e2d35823939baad5b1d143f515ba4b5b58c36b4dc7f5ffbc29266573d6cfd63b841d25c5b8fcae8b9e8dea862039e37c263fc4168997cd4fccdbdf80a3de570e75a4b0abad329462fe0dee1e4e00be2435f69c2e3a8b94504295af472801e7fde4b37fa3bc35e8af651fd9ba8b1f7864f2ded73a21c555f6d141628351cce96dc3832de13457171093b31c077d0d78838144b991e7e5425df8eefe4d006bc3a4d01063f7fbe5dcc050a739815dce7b21f2e2b3974900f346df7f9ca4c137c0a856cd59d9b187e732df6cf211a4192453a1ede756521016f71ad93d8e82230fb949fe69e7aa92fb68f80ba932048a552da670544427464d51fb377e03156bfb5a73e886cad3e6b6b59e39992886ad445ab526ff4e63b5e849fef74e09b206013d95e7eb816ce3031118b697be7f4c0029175bbc46538632e88af1fc769a40c6d6900a8bf441584bfdd1214af43f18b44ccf40b1e15c9fe76a21a816ca22e1d7a82a3c41e5b77fb1ed712b0aa42b3da3e842ca4c42bcd66168384d0c2ca30f1614c785d0243609f60842eda33fe5291dfdb5726343f5b9be888a9ef554d625f1d0190c55d21423683da098b545170f690744db7fdf519588becbdcb3ce20699c0de72c51da5961354fa0d8da8c9dbe154b757d3d07210d113f526fcad476bcdb3ccb03aaa227cb8564bf78fbe16a4112262f0a68aa756174f58d585bbe9542666f5dba9fe9c383b289fea55b60cfdc9168abbe12ddc669203d6138e85386973d2a679e8e3c03a1a691d0b478586100c5e12fd76016cbe244e126c0a6a1831c1144d94e9d6b900a4c3d8b1332d379d117b8dd46fa1a25ba87bfa594a261abc4a2e090d89a54533ef1a1c640edfc36b8b4bc777b6a1560550dea7e9307eddc980f4ed71c97fea2a9c4411548c6fb9827c12a3bf304d27c3ad29ac4161518bf6aaf9f6b3888e20114fedebea81d15df1df7992f3030b1a196e35255180531c97ef10b9fc98ccebe372eae4f50e35af8fcbb0caf0f094a604f04c7479ad6aa18033a768e64f6ded534638d5e8b9b2b3e9b550e33561fe179de2167dee3f2dc8c6073ed28cd06213e55aef83329e8d49e29d12ecf76f39c8062f05ef7703b6fc0e5e218992043ee5468cce0753bb1bd83dc5f373e6fac3f7038f0213ea83defb4a4da5f1129f6caaed47da97ab8f711a28c089f13ea70678dfd664f1902d6e854ebb4cc6a57800ac60a4061f8ede224d0976a7cdd81ea8ad85d91a7dee8f70272b791d2a4794ae187479813fb37a9dfde88ce9137dfb04a1f3f8d6d7d75d85653e16dde81e92823077587ffb9f2f565bb8e")
    let dec1024 = mlkem.decapsulation_key1024_decapsulate(dk1024, ct1024)
    when dec1024 is {
        Result.ok(value: shared) => {
            testing.equal(hex.encode(shared), "41e1cef7ec32705079ffed3c450bef568ac31ca70064ca944ccaded14ef92bdc", "1024 decaps matches reference")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function seed64() -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < 64 {
        bytes.append(out, (i * 7 + 3) & 255)
        i += 1
    }
    return out
}

function test768() {
    testing.equal(mlkem.ciphertext_size768(), 1088, "768 ciphertext size")
    testing.equal(mlkem.encapsulation_key_size768(), 1184, "768 ek size")
    testing.equal(mlkem.ciphertext_size1024(), 1568, "1024 ciphertext size")
    testing.equal(mlkem.encapsulation_key_size1024(), 1568, "1024 ek size")
    testing.equal(mlkem.seed_size(), 64, "seed size")
    testing.equal(mlkem.shared_key_size(), 32, "shared key size")

    let seed = seed64()
    let key_result = mlkem.new_decapsulation_key768(seed)
    let mutable dk = MlkemDecapsulationKey768(state: MlkemPrivState(seed: bytes.new(), z: bytes.new(), s_hat: [], pub: MlkemPubState(ek: bytes.new(), t_hat: [], a: [], rho: bytes.new(), h: bytes.new())))
    when key_result is {
        Result.ok(value: k) => { dk = k }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(bytes.equal(mlkem.decapsulation_key768_bytes(dk), seed), true, "768 seed roundtrip")
    let ek = mlkem.decapsulation_key768_encapsulation_key(dk)
    let ek_bytes = mlkem.encapsulation_key768_bytes(ek)
    testing.equal(bytes.length(ek_bytes), 1184, "768 ek bytes length")
    let parsed_result = mlkem.new_encapsulation_key768(ek_bytes)
    let mutable parsed = ek
    when parsed_result is {
        Result.ok(value: p) => { parsed = p }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let enc_result = mlkem.encapsulation_key768_encapsulate(parsed)
    let mutable shared = bytes.new()
    let mutable ct = bytes.new()
    when enc_result is {
        Result.ok(value: pair) => {
            let (s, c) = pair
            shared = s
            ct = c
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(bytes.length(shared), 32, "768 shared len")
    testing.equal(bytes.length(ct), 1088, "768 ct len")
    let dec_result = mlkem.decapsulation_key768_decapsulate(dk, ct)
    when dec_result is {
        Result.ok(value: got) => {
            testing.equal(bytes.equal(got, shared), true, "768 shared matches")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Implicit rejection: a tampered ciphertext must yield a different 32-byte key.
    let bad = bytes.copy(ct)
    let first = byte_at(bad, 0)
    set_byte(bad, 0, first ^ 1)
    let reject_result = mlkem.decapsulation_key768_decapsulate(dk, bad)
    when reject_result is {
        Result.ok(value: got) => {
            testing.equal(bytes.length(got), 32, "768 rejected key len")
            testing.equal(bytes.equal(got, shared), false, "768 rejected key differs")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Wrong-length inputs are rejected.
    let short_seed = bytes.new()
    let bad_seed = mlkem.new_decapsulation_key768(short_seed)
    when bad_seed is {
        Result.ok(value: k) => { testing.fail("short seed accepted") }
        Result.error(problem: e) => { }
    }
    let bad_ek = mlkem.new_encapsulation_key768(bytes.new())
    when bad_ek is {
        Result.ok(value: k) => { testing.fail("short ek accepted") }
        Result.error(problem: e) => { }
    }
    let bad_ct = mlkem.decapsulation_key768_decapsulate(dk, bytes.new())
    when bad_ct is {
        Result.ok(value: k) => { testing.fail("short ct accepted") }
        Result.error(problem: e) => { }
    }
}

function test1024() {
    let seed = seed64()
    let key_result = mlkem.new_decapsulation_key1024(seed)
    let mutable dk = MlkemDecapsulationKey1024(state: MlkemPrivState(seed: bytes.new(), z: bytes.new(), s_hat: [], pub: MlkemPubState(ek: bytes.new(), t_hat: [], a: [], rho: bytes.new(), h: bytes.new())))
    when key_result is {
        Result.ok(value: k) => { dk = k }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(bytes.equal(mlkem.decapsulation_key1024_bytes(dk), seed), true, "1024 seed roundtrip")
    let ek = mlkem.decapsulation_key1024_encapsulator(dk)
    let ek_bytes = mlkem.encapsulation_key1024_bytes(ek)
    testing.equal(bytes.length(ek_bytes), 1568, "1024 ek bytes length")
    let parsed_result = mlkem.new_encapsulation_key1024(ek_bytes)
    let mutable parsed = ek
    when parsed_result is {
        Result.ok(value: p) => { parsed = p }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let enc_result = mlkem.encapsulation_key1024_encapsulate(parsed)
    let mutable shared = bytes.new()
    let mutable ct = bytes.new()
    when enc_result is {
        Result.ok(value: pair) => {
            let (s, c) = pair
            shared = s
            ct = c
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(bytes.length(shared), 32, "1024 shared len")
    testing.equal(bytes.length(ct), 1568, "1024 ct len")
    let dec_result = mlkem.decapsulation_key1024_decapsulate(dk, ct)
    when dec_result is {
        Result.ok(value: got) => {
            testing.equal(bytes.equal(got, shared), true, "1024 shared matches")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let bad = bytes.copy(ct)
    let last = byte_at(bad, bytes.length(bad) - 1)
    set_byte(bad, bytes.length(bad) - 1, last ^ 128)
    let reject_result = mlkem.decapsulation_key1024_decapsulate(dk, bad)
    when reject_result is {
        Result.ok(value: got) => {
            testing.equal(bytes.equal(got, shared), false, "1024 rejected key differs")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function test_random_keygen() {
    let result768 = mlkem.generate_key768()
    let mutable dk768 = MlkemDecapsulationKey768(state: MlkemPrivState(seed: bytes.new(), z: bytes.new(), s_hat: [], pub: MlkemPubState(ek: bytes.new(), t_hat: [], a: [], rho: bytes.new(), h: bytes.new())))
    when result768 is {
        Result.ok(value: k) => { dk768 = k }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let ek768 = mlkem.decapsulation_key768_encapsulation_key(dk768)
    let enc768 = mlkem.encapsulation_key768_encapsulate(ek768)
    when enc768 is {
        Result.ok(value: pair) => {
            let (shared, ct) = pair
            let dec = mlkem.decapsulation_key768_decapsulate(dk768, ct)
            when dec is {
                Result.ok(value: got) => { testing.equal(bytes.equal(got, shared), true, "random 768 roundtrip") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let result1024 = mlkem.generate_key1024()
    let mutable dk1024 = MlkemDecapsulationKey1024(state: MlkemPrivState(seed: bytes.new(), z: bytes.new(), s_hat: [], pub: MlkemPubState(ek: bytes.new(), t_hat: [], a: [], rho: bytes.new(), h: bytes.new())))
    when result1024 is {
        Result.ok(value: k) => { dk1024 = k }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let ek1024 = mlkem.decapsulation_key1024_encapsulation_key(dk1024)
    let enc1024 = mlkem.encapsulation_key1024_encapsulate(ek1024)
    when enc1024 is {
        Result.ok(value: pair) => {
            let (shared, ct) = pair
            let dec = mlkem.decapsulation_key1024_decapsulate(dk1024, ct)
            when dec is {
                Result.ok(value: got) => { testing.equal(bytes.equal(got, shared), true, "random 1024 roundtrip") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function main() {
    test768()
    test1024()
    test_random_keygen()
    test_reference_vectors()
    print("mlkem ok")
}

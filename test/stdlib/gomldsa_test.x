import bytes
import crypto
import hex
import mldsa
import sha3
import strings
import testing

function byte_at(data: Bytes, index: integer) -> integer {
    let got = bytes.get(data, index)
    when got is {
        Option.some(value: v) => { return v }
        Option.none => { return 0 }
    }
    return 0
}

function flip_byte(data: Bytes, index: integer) {
    let current = byte_at(data, index)
    bytes.set(data, index, (current ^ 1) & 255)
}

function from_hex(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { testing.fail("hex decode: " + e.message) }
    }
    return bytes.new()
}

function seed32() -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < 32 {
        bytes.append(out, i)
        i += 1
    }
    return out
}

function zero_bytes(count: integer) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < count {
        bytes.append(out, 0)
        i += 1
    }
    return out
}

function concat_bytes(first: Bytes, second: Bytes) -> Bytes {
    let out = bytes.new()
    bytes.append_bytes(out, first)
    bytes.append_bytes(out, second)
    return out
}

function shake256_or_fail(data: Bytes, count: integer, label: string) -> Bytes {
    when sha3.shake256(data, count) is {
        Result.ok(value: out) => { return out }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return bytes.new()
}

function compute_mu(public_bytes: Bytes, message: Bytes, context: string) -> Bytes {
    let tr = shake256_or_fail(public_bytes, 64, "tr")
    let context_bytes = bytes.from_string(context)
    let input = bytes.new()
    bytes.append_bytes(input, tr)
    bytes.append(input, 0)
    bytes.append(input, bytes.length(context_bytes))
    bytes.append_bytes(input, context_bytes)
    bytes.append_bytes(input, message)
    return shake256_or_fail(input, 64, "mu")
}

function dummy_public_key() -> MldsaPublicKey {
    return MldsaPublicKey(raw: bytes.new(), params: mldsa.mldsa44(), tr: bytes.new())
}

function dummy_private_key() -> MldsaPrivateKey {
    return MldsaPrivateKey(seed: bytes.new(), params: mldsa.mldsa44(), pub: dummy_public_key(), a: [], s1_hat: [], s2_hat: [], t0_hat: [], k_seed: bytes.new())
}

function expect_ok(result: Result<unit, Error>, label: string) {
    when result is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
}

function expect_err(result: Result<unit, Error>, label: string) {
    when result is {
        Result.ok(value: _) => { testing.fail(label + ": expected verification error") }
        Result.error(problem: _) => { }
    }
}

function expect_sign_err(result: Result<Bytes, Error>, label: string) {
    when result is {
        Result.ok(value: _) => { testing.fail(label + ": expected signing error") }
        Result.error(problem: _) => { }
    }
}

function expect_key_err(result: Result<MldsaPrivateKey, Error>, label: string) {
    when result is {
        Result.ok(value: _) => { testing.fail(label + ": expected private key error") }
        Result.error(problem: _) => { }
    }
}

function expect_public_key_err(result: Result<MldsaPublicKey, Error>, label: string) {
    when result is {
        Result.ok(value: _) => { testing.fail(label + ": expected public key error") }
        Result.error(problem: _) => { }
    }
}

function new_key_or_fail(params: MldsaParameters, seed: Bytes, label: string) -> MldsaPrivateKey {
    let mutable key = dummy_private_key()
    when mldsa.new_private_key(params, seed) is {
        Result.ok(value: sk) => { key = sk }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return key
}

function generate_key_or_fail(params: MldsaParameters, label: string) -> MldsaPrivateKey {
    let mutable key = dummy_private_key()
    when mldsa.generate_key(params) is {
        Result.ok(value: sk) => { key = sk }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return key
}

function new_public_or_fail(params: MldsaParameters, encoded: Bytes, label: string) -> MldsaPublicKey {
    let mutable key = dummy_public_key()
    when mldsa.new_public_key(params, encoded) is {
        Result.ok(value: pk) => { key = pk }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return key
}

function sign_or_fail(result: Result<Bytes, Error>, label: string) -> Bytes {
    when result is {
        Result.ok(value: sig) => { return sig }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return bytes.new()
}

function test_size_constants() {
    testing.equal(mldsa.PRIVATE_KEY_SIZE, 32, "PrivateKeySize")
    testing.equal(mldsa.MLDSA44_PUBLIC_KEY_SIZE, 1312, "MLDSA44PublicKeySize")
    testing.equal(mldsa.MLDSA44_SIGNATURE_SIZE, 2420, "MLDSA44SignatureSize")
    testing.equal(mldsa.MLDSA65_PUBLIC_KEY_SIZE, 1952, "MLDSA65PublicKeySize")
    testing.equal(mldsa.MLDSA65_SIGNATURE_SIZE, 3309, "MLDSA65SignatureSize")
    testing.equal(mldsa.MLDSA87_PUBLIC_KEY_SIZE, 2592, "MLDSA87PublicKeySize")
    testing.equal(mldsa.MLDSA87_SIGNATURE_SIZE, 4627, "MLDSA87SignatureSize")
}

function test_parameter_sets_and_options() {
    let p44: MldsaParameters = mldsa.mldsa44()
    let p65: MldsaParameters = mldsa.mldsa65()
    let p87: MldsaParameters = mldsa.mldsa87()
    testing.equal(p44.public_key_size(), 1312, "44 pk size method")
    testing.equal(p44.signature_size(), 2420, "44 sig size method")
    testing.equal(p44.string(), "ML-DSA-44", "44 string method")
    testing.equal(p65.public_key_size(), 1952, "65 pk size method")
    testing.equal(p65.signature_size(), 3309, "65 sig size method")
    testing.equal(p65.string(), "ML-DSA-65", "65 string method")
    testing.equal(p87.public_key_size(), 2592, "87 pk size method")
    testing.equal(p87.signature_size(), 4627, "87 sig size method")
    testing.equal(p87.string(), "ML-DSA-87", "87 string method")
    testing.equal(mldsa.parameters_public_key_size(p65), 1952, "65 pk size fn")
    testing.equal(mldsa.parameters_signature_size(p87), 4627, "87 sig size fn")
    testing.equal(mldsa.parameters_string(p44), "ML-DSA-44", "44 string fn")
    let opts: MldsaOptions = MldsaOptions(context: "abc")
    testing.equal(opts.context, "abc", "options context field")
    testing.equal(opts.hash_func(), 0, "options hash func method")
    testing.equal(mldsa.options_hash_func(opts), 0, "options hash func fn")
    testing.equal(mldsa.HASH_SHA512, 7, "sha512 hash constant")
}

function check_param_set(params: MldsaParameters, label: string, expected_pk_hash: string, expected_det_hash: string, expected_ctx_hash: string) {
    let pk_size = mldsa.parameters_public_key_size(params)
    let sig_size = mldsa.parameters_signature_size(params)
    let seed = seed32()
    let sk = new_key_or_fail(params, seed, label + " new private key")
    testing.equal(bytes.equal(mldsa.private_key_bytes(sk), seed), true, label + " seed bytes")

    let pub = mldsa.private_key_public_key(sk)
    let pub_alt = mldsa.private_key_public(sk)
    testing.equal(mldsa.public_key_equal(pub, pub_alt), true, label + " Public equals PublicKey")
    let pk_bytes = mldsa.public_key_bytes(pub)
    testing.equal(bytes.length(pk_bytes), pk_size, label + " public key size")
    testing.equal(hex.encode(crypto.sha256(pk_bytes)), expected_pk_hash, label + " public key Go reference")
    let params_from_pub = mldsa.public_key_parameters(pub)
    testing.equal(mldsa.parameters_string(params_from_pub), mldsa.parameters_string(params), label + " public key parameters")
    testing.equal(mldsa.parameters_public_key_size(params_from_pub), pk_size, label + " public key parameters size")

    let parsed_pub = new_public_or_fail(params, pk_bytes, label + " new public key")
    testing.equal(mldsa.public_key_equal(pub, parsed_pub), true, label + " public key roundtrip")

    let sk_roundtrip = new_key_or_fail(params, mldsa.private_key_bytes(sk), label + " private key roundtrip")
    testing.equal(mldsa.private_key_equal(sk, sk_roundtrip), true, label + " private key equal roundtrip")
    let other_seed = bytes.copy(seed)
    flip_byte(other_seed, 0)
    let sk_other = new_key_or_fail(params, other_seed, label + " other key")
    testing.equal(mldsa.private_key_equal(sk, sk_other), false, label + " different private keys unequal")
    testing.equal(mldsa.public_key_equal(pub, mldsa.private_key_public_key(sk_other)), false, label + " different public keys unequal")

    // Record methods (typed locals keep static method resolution).
    let typed_params: MldsaParameters = params
    testing.equal(typed_params.public_key_size(), pk_size, label + " typed params pk size")
    let typed_sk: MldsaPrivateKey = sk
    testing.equal(bytes.equal(typed_sk.bytes(), seed), true, label + " private key bytes method")
    testing.equal(typed_sk.equal(sk_roundtrip), true, label + " private key equal method")
    let typed_pub_raw: MldsaPublicKey = typed_sk.public_key()
    let typed_pub: MldsaPublicKey = typed_pub_raw
    testing.equal(bytes.equal(typed_pub.bytes(), pk_bytes), true, label + " public key bytes method")
    testing.equal(typed_pub.equal(pub), true, label + " public key equal method")
    let typed_pub_params: MldsaParameters = typed_pub.parameters()
    testing.equal(typed_pub_params.string(), mldsa.parameters_string(params), label + " public key parameters method")
    let typed_pub_public: MldsaPublicKey = typed_sk.public()
    testing.equal(mldsa.public_key_equal(typed_pub_public, pub), true, label + " public method")

    let message = bytes.from_string("hello mldsa")
    let opts_empty: MldsaOptions = MldsaOptions(context: "")
    let opts_ctx: MldsaOptions = MldsaOptions(context: "ctx")
    let sig_det = sign_or_fail(mldsa.private_key_sign_deterministic(sk, message, opts_empty), label + " deterministic sign")
    testing.equal(bytes.length(sig_det), sig_size, label + " deterministic signature size")
    testing.equal(hex.encode(crypto.sha256(sig_det)), expected_det_hash, label + " deterministic signature Go reference")
    let sig_det_second = sign_or_fail(mldsa.private_key_sign_deterministic(sk, message, opts_empty), label + " deterministic sign repeat")
    testing.equal(bytes.equal(sig_det, sig_det_second), true, label + " deterministic signing stable")
    let sig_det_default = sign_or_fail(mldsa.private_key_sign_deterministic(sk, message), label + " deterministic default opts")
    testing.equal(bytes.equal(sig_det, sig_det_default), true, label + " default empty options match")
    expect_ok(mldsa.verify(pub, message, sig_det, opts_empty), label + " verify deterministic")
    expect_ok(mldsa.verify(pub, message, sig_det), label + " verify default opts")
    let sig_ctx = sign_or_fail(mldsa.private_key_sign_deterministic(sk, message, opts_ctx), label + " context sign")
    testing.equal(bytes.length(sig_ctx), sig_size, label + " context signature size")
    testing.equal(hex.encode(crypto.sha256(sig_ctx)), expected_ctx_hash, label + " context signature Go reference")
    testing.equal(bytes.equal(sig_det, sig_ctx), false, label + " context changes signature")
    expect_ok(mldsa.verify(pub, message, sig_ctx, opts_ctx), label + " verify context")
    expect_err(mldsa.verify(pub, message, sig_det, opts_ctx), label + " context mismatch rejects")
    expect_err(mldsa.verify(pub, message, sig_ctx, opts_empty), label + " empty context rejects context signature")

    // Record sign methods.
    let method_det = sign_or_fail(typed_sk.sign_deterministic(message, opts_empty), label + " method deterministic")
    testing.equal(bytes.equal(method_det, sig_det), true, label + " sign_deterministic method matches")
    let sig_hedged_a = sign_or_fail(mldsa.private_key_sign(sk, message, opts_empty), label + " hedged sign A")
    let sig_hedged_b = sign_or_fail(mldsa.private_key_sign(sk, message, opts_empty), label + " hedged sign B")
    testing.equal(bytes.length(sig_hedged_a), sig_size, label + " hedged signature size")
    testing.equal(bytes.length(sig_hedged_b), sig_size, label + " hedged signature size B")
    testing.equal(bytes.equal(sig_hedged_a, sig_hedged_b), false, label + " hedged signatures differ")
    expect_ok(mldsa.verify(pub, message, sig_hedged_a, opts_empty), label + " verify hedged A")
    expect_ok(mldsa.verify(pub, message, sig_hedged_b, opts_empty), label + " verify hedged B")
    let method_hedged = sign_or_fail(typed_sk.sign(message, opts_ctx), label + " method hedged")
    expect_ok(mldsa.verify(pub, message, method_hedged, opts_ctx), label + " verify method hedged")

    // Internal Sign_internal / Verify_internal with explicit message representative and rnd.
    let mu = compute_mu(pk_bytes, message, "")
    let mu_ctx = compute_mu(pk_bytes, message, "ctx")
    let zeros = zero_bytes(32)
    let sig_internal = sign_or_fail(mldsa.sign_internal(sk, mu, zeros), label + " sign_internal zero rnd")
    testing.equal(bytes.equal(sig_internal, sig_det), true, label + " sign_internal matches deterministic")
    let sig_internal_det = sign_or_fail(mldsa.sign_internal_deterministic(sk, mu), label + " sign_internal_deterministic")
    testing.equal(bytes.equal(sig_internal_det, sig_det), true, label + " sign_internal_deterministic matches")
    let rnd = zero_bytes(32)
    flip_byte(rnd, 0)
    let sig_internal_rnd = sign_or_fail(mldsa.sign_internal(sk, mu, rnd), label + " sign_internal hedged")
    testing.equal(bytes.equal(sig_internal_rnd, sig_det), false, label + " sign_internal rnd changes signature")
    expect_ok(mldsa.verify_internal(pub, mu, sig_internal_rnd), label + " verify_internal hedged")
    expect_ok(mldsa.verify_internal(pub, mu_ctx, sig_ctx), label + " verify_internal context")
    expect_err(mldsa.verify_internal(pub, mu_ctx, sig_internal_rnd), label + " verify_internal context mismatch")
    expect_sign_err(mldsa.sign_internal(sk, bytes.slice(mu, 0, 32), zeros), label + " sign_internal short mu")
    expect_sign_err(mldsa.sign_internal(sk, mu, bytes.new()), label + " sign_internal short rnd")
    expect_err(mldsa.verify_internal(pub, bytes.slice(mu, 0, 63), sig_det), label + " verify_internal short mu")

    // Tampering and malformed inputs.
    let tampered_message = bytes.copy(message)
    flip_byte(tampered_message, 0)
    expect_err(mldsa.verify(pub, tampered_message, sig_det, opts_empty), label + " tampered message")
    let tampered_sig_challenge = bytes.copy(sig_det)
    flip_byte(tampered_sig_challenge, 0)
    expect_err(mldsa.verify(pub, message, tampered_sig_challenge, opts_empty), label + " tampered challenge")
    let tampered_sig_body = bytes.copy(sig_det)
    flip_byte(tampered_sig_body, bytes.length(sig_det) / 2)
    expect_err(mldsa.verify(pub, message, tampered_sig_body, opts_empty), label + " tampered z")
    let tampered_sig_hint = bytes.copy(sig_det)
    flip_byte(tampered_sig_hint, bytes.length(sig_det) - 1)
    expect_err(mldsa.verify(pub, message, tampered_sig_hint, opts_empty), label + " tampered hint")
    let short_sig = bytes.slice(sig_det, 0, sig_size - 1)
    expect_err(mldsa.verify(pub, message, short_sig, opts_empty), label + " short signature")
    let long_sig = concat_bytes(sig_det, bytes.from_string("x"))
    expect_err(mldsa.verify(pub, message, long_sig, opts_empty), label + " long signature")
    let short_seed = bytes.slice(seed, 0, 31)
    expect_key_err(mldsa.new_private_key(params, short_seed), label + " short seed")
    let long_seed = concat_bytes(seed, bytes.from_string("x"))
    expect_key_err(mldsa.new_private_key(params, long_seed), label + " long seed")
    let short_pk = bytes.slice(pk_bytes, 0, pk_size - 1)
    expect_public_key_err(mldsa.new_public_key(params, short_pk), label + " short public key")
    let long_pk = concat_bytes(pk_bytes, bytes.from_string("x"))
    expect_public_key_err(mldsa.new_public_key(params, long_pk), label + " long public key")

    let long_context = strings.repeat("a", 256)
    expect_sign_err(mldsa.private_key_sign_deterministic(sk, message, MldsaOptions(context: long_context)), label + " long context deterministic")
    expect_sign_err(mldsa.private_key_sign(sk, message, MldsaOptions(context: long_context)), label + " long context hedged")
    expect_err(mldsa.verify(pub, message, sig_det, MldsaOptions(context: long_context)), label + " long context verify")

    // Random key generation via crand.
    let generated = generate_key_or_fail(params, label + " generate key")
    let generated_again = generate_key_or_fail(params, label + " generate key again")
    testing.equal(bytes.length(mldsa.private_key_bytes(generated)), 32, label + " generated seed size")
    testing.equal(mldsa.private_key_equal(generated, generated_again), false, label + " generated keys differ")
    let generated_pub = mldsa.private_key_public_key(generated)
    testing.equal(bytes.length(mldsa.public_key_bytes(generated_pub)), pk_size, label + " generated public key size")
    let generated_sig = sign_or_fail(mldsa.private_key_sign_deterministic(generated, message), label + " generated key sign")
    expect_ok(mldsa.verify(generated_pub, message, generated_sig), label + " generated key verify")
}

function test_max_context() {
    let params = mldsa.mldsa44()
    let sk = new_key_or_fail(params, seed32(), "max ctx key")
    let pub = mldsa.private_key_public_key(sk)
    let msg = bytes.from_string("context boundary")
    let max_ctx = strings.repeat("a", 255)
    let sig = sign_or_fail(mldsa.private_key_sign_deterministic(sk, msg, MldsaOptions(context: max_ctx)), "max ctx sign")
    expect_ok(mldsa.verify(pub, msg, sig, MldsaOptions(context: max_ctx)), "max ctx verify")
    let utf8_ctx = strings.repeat("é", 128)
    expect_sign_err(mldsa.private_key_sign_deterministic(sk, msg, MldsaOptions(context: utf8_ctx)), "utf8 context byte limit")
}

function test_acvp_vectors() {
    // ACVP ML-DSA Sign_internal rejection-path known-answer tests (from the
    // FIPS 204 validation test vectors used by Go's crypto/mldsa tests).
    let params44 = mldsa.mldsa44()
    let seed44 = from_hex("5C624FCC1862452452D0C665840D8237F43108E5499EDCDC108FBC49D596E4B7")
    let mu44 = from_hex("2ad1c72bb0fcbe28099ce8bd2ed836dfebe520aad38fbac66ef785a3cfb10fb419327fa57818ee4e3718da4be48d24b59a208f8807271fdb7eda6e60141bd263")
    let sk44 = new_key_or_fail(params44, seed44, "acvp 44 key")
    let sig44 = sign_or_fail(mldsa.sign_internal_deterministic(sk44, mu44), "acvp 44 sign")
    testing.equal(hex.encode(crypto.sha256(sig44)), "dcc71a421bc6ffafb7df0c7f6d018a19ada154d1e2ee360ed533cecd5dc980ad", "acvp 44 path 1")

    let params65 = mldsa.mldsa65()
    let seed65 = from_hex("F215BA2280D86F142012FC05FFC04F2C7D22FF5DD7D69AA0EFB081E3A53E9318")
    let mu65 = from_hex("35cdb7dddbed44af4641bac659f46598ed769ea9693fd4ed2152b84c45811d2e66eded1eb20cde1c1f4b82642a330d8e86ac432a2aefaa56cd9b2b5f4affd450")
    let sk65 = new_key_or_fail(params65, seed65, "acvp 65 key")
    let sig65 = sign_or_fail(mldsa.sign_internal_deterministic(sk65, mu65), "acvp 65 sign")
    testing.equal(hex.encode(crypto.sha256(sig65)), "c027d21b21fa75abe7f35cd84a54e2e83bd352140bc8c49eab2c45004e7268a7", "acvp 65 path 4")
}

function test_invalid_parameters() {
    let bad: MldsaParameters = MldsaParameters(name: "ML-DSA-44", pk_size: 1312, sig_size: 2420, k: 5, l: 4, eta: 2, gamma1_bits: 17, gamma2_div: 88, tau: 39, omega: 80, lambda: 128)
    expect_key_err(mldsa.new_private_key(bad, seed32()), "invalid parameters private key")
    when mldsa.generate_key(bad) is {
        Result.ok(value: _) => { testing.fail("invalid parameters accepted by generate_key") }
        Result.error(problem: _) => { }
    }
    expect_public_key_err(mldsa.new_public_key(bad, bytes.new()), "invalid parameters public key")
}

function main() {
    test_size_constants()
    test_parameter_sets_and_options()
    check_param_set(mldsa.mldsa44(), "ML-DSA-44",
        "9f107644c1084526af3bc8098680b05499a2325a644e388fb4f970e058d19d46",
        "538adb0188aeed995a18a499ad13278bc2f67df49149191177b2cb1a70a435e1",
        "642800501b81d50be3e1d4be2419d16dc8f72b8c69f9a6189b078452e58f13ad")
    check_param_set(mldsa.mldsa65(), "ML-DSA-65",
        "d666806e11cee19a7c989f7445f90dd419cf4d2d51db8c0fdb4c0f0a542238c9",
        "ebc5c19c2414ff6c117a5b0ec2fb4e3d6485e08db3a2c7242ac0cb6a346bde58",
        "80cee3c3e59251e229d10fbae50d59ec9c927293ac4eeaea29c167d71c2b3b29")
    check_param_set(mldsa.mldsa87(), "ML-DSA-87",
        "91dc389cfaa01470b7f66eee45a4ae9026d154817c754dfe22298b3fa241ffcd",
        "f23198b79112681a07246a653fe271c000e5f67a8ab512b4e7da31cd4afe5064",
        "51472395944b743b7aacb1880ed2aefefcfd5a18f0762236b41214c1b2f69a6d")
    test_max_context()
    test_acvp_vectors()
    test_invalid_parameters()
    print("mldsa ok")
}

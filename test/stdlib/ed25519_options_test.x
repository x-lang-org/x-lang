import bytes
import crypto
import ed25519
import hex
import testing

function decode_hex(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { testing.fail("hex decode: " + e.message) }
    }
    return bytes.new()
}

function expect_ok(result: Result<unit, Error>, label: string) {
    let mutable ok = false
    let mutable message = ""
    when result is {
        Result.ok(value: _) => { ok = true }
        Result.error(problem: e) => { message = e.message }
    }
    let mutable detail = label
    if message.length() > 0 then { detail = label + ": " + message }
    testing.is_true(ok, detail)
}

function expect_error(result: Result<unit, Error>, label: string) {
    let mutable failed = false
    when result is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { failed = true }
    }
    testing.is_true(failed, label)
}

function main() {
    // RFC 8032 section 7.2 Ed25519ctx vector.
    let ctx_private = decode_hex("0305334e381af78f141cb666f6199f57bc3495335a256a95bd2a55bf546663f6dfc9425e4f968f7f0c29f0259cf5f9aed6851c2bb4ad8bfb860cfee0ab248292")
    let ctx_public = decode_hex("dfc9425e4f968f7f0c29f0259cf5f9aed6851c2bb4ad8bfb860cfee0ab248292")
    let ctx_message = decode_hex("f726936d19c800494e3fdaff20b276a8")
    let ctx_sig = decode_hex("55a4cc2f70a54e04288c5f4cd1e45a7bb520b36292911876cada7323198dd87a8b36950b95130022907a7fb7c4e9b2d5f6cca685a587b4b21f4b888e4e7edb0d")
    when ed25519.public_key(bytes.slice(ctx_private, 0, 32)) is {
        Result.error(problem: e) => { testing.fail("public key: " + e.message) }
        Result.ok(value: derived) => { testing.is_true(bytes.equal(derived, ctx_public), "ctx public key") }
    }
    let ctx_opts = EdOptions(hash: 0, context: "foo")
    testing.equal(ed25519.options_hash_func(ctx_opts), 0, "options hash func zero")
    expect_ok(ed25519.verify_with_options(ctx_public, ctx_message, ctx_sig, ctx_opts), "ed25519ctx valid")
    expect_error(ed25519.verify_with_options(ctx_public, decode_hex("f726936d19c800494e3fdaff20b276a9"), ctx_sig, ctx_opts), "ed25519ctx wrong message")
    let wrong_ctx_opts = EdOptions(hash: 0, context: "bar")
    expect_error(ed25519.verify_with_options(ctx_public, ctx_message, ctx_sig, wrong_ctx_opts), "ed25519ctx wrong context")
    let pure_opts = EdOptions(hash: 0, context: "")
    expect_error(ed25519.verify_with_options(ctx_public, ctx_message, ctx_sig, pure_opts), "ed25519ctx signature rejected as pure")

    // RFC 8032 section 7.3 Ed25519ph vector (message "abc", prehashed with SHA-512).
    let ph_private = decode_hex("833fe62409237b9d62ec77587520911e9a759cec1d19755b7da901b96dca3d42ec172b93ad5e563bf4932c70e1245034c35467ef2efd4d64ebf819683467e2bf")
    let ph_public = decode_hex("ec172b93ad5e563bf4932c70e1245034c35467ef2efd4d64ebf819683467e2bf")
    let ph_sig = decode_hex("98a70222f0b8121aa9d30f813d683f809e462b469c7ff87639499bb94e6dae4131f85042463c2a355a2003d062adf5aaa10b8c61e636062aaad11c2a26083406")
    when ed25519.public_key(bytes.slice(ph_private, 0, 32)) is {
        Result.error(problem: e) => { testing.fail("ph public key: " + e.message) }
        Result.ok(value: derived) => { testing.is_true(bytes.equal(derived, ph_public), "ph public key") }
    }
    let prehash = crypto.sha512(bytes.from_string("abc"))
    let ph_opts = EdOptions(hash: 7, context: "")
    testing.equal(ed25519.options_hash_func(ph_opts), 7, "options hash func sha512")
    expect_ok(ed25519.verify_with_options(ph_public, prehash, ph_sig, ph_opts), "ed25519ph valid")
    let wrong_hash = crypto.sha512(bytes.from_string("abd"))
    expect_error(ed25519.verify_with_options(ph_public, wrong_hash, ph_sig, ph_opts), "ed25519ph wrong prehash")
    expect_error(ed25519.verify_with_options(ph_public, bytes.from_string("abc"), ph_sig, ph_opts), "ed25519ph requires 64-byte prehash")
    let bad_hash_opts = EdOptions(hash: 5, context: "")
    expect_error(ed25519.verify_with_options(ph_public, prehash, ph_sig, bad_hash_opts), "ed25519ph wrong hash id")
    print("ed25519 options ok")
}

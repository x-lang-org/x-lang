// X standard library: Go crypto package common constants and interfaces (module gocryptox)
//
// Covers the package-level API of Go's crypto package: the Hash enum with its
// digest sizes, names and one-shot/streaming dispatch over module crypto's
// implementations, and record-based witnesses for the Signer, MessageSigner,
// Decrypter, Encapsulator and Decapsulator interfaces.

module gocryptox

import bytes
import crypto
import errors

alias GoCryptoHash = integer

record GoCryptoPublicKey {
    data: Bytes,
}

record GoCryptoPrivateKey {
    data: Bytes,
}

record GoCryptoSignerOpts {
    hash: integer,
}

record GoCryptoSigner {
    public: GoCryptoPublicKey,
    sign: function(Bytes, GoCryptoSignerOpts) -> Result<Bytes, Error>,
}

record GoCryptoMessageSigner {
    signer: GoCryptoSigner,
    sign_message: function(Bytes, GoCryptoSignerOpts) -> Result<Bytes, Error>,
}

record GoCryptoDecrypterOpts {
    data: Bytes,
}

record GoCryptoDecrypter {
    public: GoCryptoPublicKey,
    decrypt: function(Bytes, GoCryptoDecrypterOpts) -> Result<Bytes, Error>,
}

record GoCryptoEncapsulator {
    key_bytes: Bytes,
    encapsulate: function() -> Result<(Bytes, Bytes), Error>,
}

record GoCryptoDecapsulator {
    encapsulator: GoCryptoEncapsulator,
    decapsulate: function(Bytes) -> Result<Bytes, Error>,
}

record GoCryptoHashState {
    algo: integer,
    data: Bytes,
}

record GoCryptoHashEntry {
    hash: integer,
    factory: function() -> GoCryptoHashState,
}

record GoCryptoHashRegistry {
    entries: [GoCryptoHashEntry],
}

// Module-level registry for RegisterHash; X records are reference values, so
// the immutable constant record holds a mutable entries list shared by all
// callers (same pattern as flagx/testing_ext global state).
constant GOCRYPTOX_HASH_REGISTRY = GoCryptoHashRegistry(entries: [])

// Go crypto.Hash constants (1 + iota ordering).
constant GOCRYPTOX_MD4 = 1
constant GOCRYPTOX_MD5 = 2
constant GOCRYPTOX_SHA1 = 3
constant GOCRYPTOX_SHA224 = 4
constant GOCRYPTOX_SHA256 = 5
constant GOCRYPTOX_SHA384 = 6
constant GOCRYPTOX_SHA512 = 7
constant GOCRYPTOX_MD5SHA1 = 8
constant GOCRYPTOX_RIPEMD160 = 9
constant GOCRYPTOX_SHA3_224 = 10
constant GOCRYPTOX_SHA3_256 = 11
constant GOCRYPTOX_SHA3_384 = 12
constant GOCRYPTOX_SHA3_512 = 13
constant GOCRYPTOX_SHA512_224 = 14
constant GOCRYPTOX_SHA512_256 = 15
constant GOCRYPTOX_BLAKE2S_256 = 16
constant GOCRYPTOX_BLAKE2B_256 = 17
constant GOCRYPTOX_BLAKE2B_384 = 18
constant GOCRYPTOX_BLAKE2B_512 = 19
constant GOCRYPTOX_MLDSAMU = 20

function gocryptox_hash_size(h: integer) -> integer {
    if h == 1 then { return 16 }
    if h == 2 then { return 16 }
    if h == 3 then { return 20 }
    if h == 4 then { return 28 }
    if h == 5 then { return 32 }
    if h == 6 then { return 48 }
    if h == 7 then { return 64 }
    if h == 8 then { return 36 }
    if h == 9 then { return 20 }
    if h == 10 then { return 28 }
    if h == 11 then { return 32 }
    if h == 12 then { return 48 }
    if h == 13 then { return 64 }
    if h == 14 then { return 28 }
    if h == 15 then { return 32 }
    if h == 16 then { return 32 }
    if h == 17 then { return 32 }
    if h == 18 then { return 48 }
    if h == 19 then { return 64 }
    if h == 20 then { return 64 }
    return 0
}

function gocryptox_hash_string(h: integer) -> string {
    if h == 1 then { return "MD4" }
    if h == 2 then { return "MD5" }
    if h == 3 then { return "SHA-1" }
    if h == 4 then { return "SHA-224" }
    if h == 5 then { return "SHA-256" }
    if h == 6 then { return "SHA-384" }
    if h == 7 then { return "SHA-512" }
    if h == 8 then { return "MD5+SHA1" }
    if h == 9 then { return "RIPEMD-160" }
    if h == 10 then { return "SHA3-224" }
    if h == 11 then { return "SHA3-256" }
    if h == 12 then { return "SHA3-384" }
    if h == 13 then { return "SHA3-512" }
    if h == 14 then { return "SHA-512/224" }
    if h == 15 then { return "SHA-512/256" }
    if h == 16 then { return "BLAKE2s-256" }
    if h == 17 then { return "BLAKE2b-256" }
    if h == 18 then { return "BLAKE2b-384" }
    if h == 19 then { return "BLAKE2b-512" }
    if h == 20 then { return "ML-DSA μ message representative" }
    return "unknown hash value " + string(h)
}

function gocryptox_hash_registry_store(
    mutable registry: GoCryptoHashRegistry,
    h: integer,
    factory: function() -> GoCryptoHashState) {
    let mutable i = 0
    while i < registry.entries.length() {
        if registry.entries[i].hash == h then {
            registry.entries[i] = GoCryptoHashEntry(hash: h, factory: factory)
            return
        }
        i += 1
    }
    registry.entries.push(GoCryptoHashEntry(hash: h, factory: factory))
}

function gocryptox_hash_registry_lookup(
    registry: GoCryptoHashRegistry,
    h: integer) -> Option<function() -> GoCryptoHashState> {
    let mutable i = 0
    while i < registry.entries.length() {
        if registry.entries[i].hash == h then {
            return Option.some(value: registry.entries[i].factory)
        }
        i += 1
    }
    return Option.none
}

function gocryptox_hash_available(h: integer) -> boolean {
    if h == 2 then { return true }
    if h == 3 then { return true }
    if h == 4 then { return true }
    if h == 5 then { return true }
    if h == 6 then { return true }
    if h == 7 then { return true }
    if h == 8 then { return true }
    if h == 10 then { return true }
    if h == 11 then { return true }
    if h == 12 then { return true }
    if h == 13 then { return true }
    if h == 14 then { return true }
    if h == 15 then { return true }
    when gocryptox_hash_registry_lookup(GOCRYPTOX_HASH_REGISTRY, h) is {
        Option.some(value: _) => { return true }
        Option.none => { }
    }
    return false
}

function gocryptox_hash_hash_func(h: integer) -> integer {
    return h
}

function gocryptox_hash_sum(h: integer, data: Bytes) -> Result<Bytes, Error> {
    if h == 2 then { return Result.ok(value: crypto.md5(data)) }
    if h == 3 then { return Result.ok(value: crypto.sha1(data)) }
    if h == 4 then { return Result.ok(value: crypto.sha224(data)) }
    if h == 5 then { return Result.ok(value: crypto.sha256(data)) }
    if h == 6 then { return Result.ok(value: crypto.sha384(data)) }
    if h == 7 then { return Result.ok(value: crypto.sha512(data)) }
    if h == 8 then {
        return Result.ok(value: crypto.concat(crypto.md5(data), crypto.sha1(data)))
    }
    if h == 10 then { return Result.ok(value: crypto.sha3_224(data)) }
    if h == 11 then { return Result.ok(value: crypto.sha3_256(data)) }
    if h == 12 then { return Result.ok(value: crypto.sha3_384(data)) }
    if h == 13 then { return Result.ok(value: crypto.sha3_512(data)) }
    if h == 14 then { return Result.ok(value: crypto.sha512_224(data)) }
    if h == 15 then { return Result.ok(value: crypto.sha512_256(data)) }
    return Result.error(problem: errors.new(
        kind: ErrorKind.invalid_input,
        message: "crypto: requested hash function unavailable: " + gocryptox_hash_string(h)))
}

function gocryptox_hash_new(h: integer) -> GoCryptoHashState {
    when gocryptox_hash_registry_lookup(GOCRYPTOX_HASH_REGISTRY, h) is {
        Option.some(value: factory) => { return factory() }
        Option.none => { }
    }
    return GoCryptoHashState(algo: h, data: bytes.new())
}

function gocryptox_hash_state_write(mutable state: GoCryptoHashState, data: Bytes) -> Result<integer, Error> {
    bytes.append_bytes(state.data, data)
    return Result.ok(value: bytes.length(data))
}

function gocryptox_hash_state_sum(state: GoCryptoHashState) -> Bytes {
    when gocryptox_hash_sum(state.algo, state.data) is {
        Result.ok(value: digest) => { return digest }
        Result.error(problem: e) => { return bytes.new() }
    }
    return bytes.new()
}

function gocryptox_hash_state_reset(mutable state: GoCryptoHashState) {
    state.data = bytes.new()
}

function gocryptox_hash_state_size(state: GoCryptoHashState) -> integer {
    return gocryptox_hash_size(state.algo)
}

function gocryptox_register_hash(h: integer, f: function() -> GoCryptoHashState) {
    if h <= 0 or h >= 21 then {
        _runtime_fail("crypto: RegisterHash of unknown hash function")
    }
    if h == 20 then {
        _runtime_fail("crypto: cannot RegisterHash for MLDSAMu")
    }
    gocryptox_hash_registry_store(GOCRYPTOX_HASH_REGISTRY, h, f)
}

function gocryptox_signer_opts_hash_func(opts: GoCryptoSignerOpts) -> integer {
    return opts.hash
}

function gocryptox_signer_public(signer: GoCryptoSigner) -> GoCryptoPublicKey {
    return signer.public
}

function gocryptox_apply_sign(f: function(Bytes, GoCryptoSignerOpts) -> Result<Bytes, Error>, digest: Bytes, opts: GoCryptoSignerOpts) -> Result<Bytes, Error> {
    return f(digest, opts)
}

function gocryptox_apply_sign_message(f: function(Bytes, GoCryptoSignerOpts) -> Result<Bytes, Error>, message: Bytes, opts: GoCryptoSignerOpts) -> Result<Bytes, Error> {
    return f(message, opts)
}

function gocryptox_apply_decrypt(f: function(Bytes, GoCryptoDecrypterOpts) -> Result<Bytes, Error>, message: Bytes, opts: GoCryptoDecrypterOpts) -> Result<Bytes, Error> {
    return f(message, opts)
}

function gocryptox_apply_encapsulate(f: function() -> Result<(Bytes, Bytes), Error>) -> Result<(Bytes, Bytes), Error> {
    return f()
}

function gocryptox_apply_decapsulate(f: function(Bytes) -> Result<Bytes, Error>, ciphertext: Bytes) -> Result<Bytes, Error> {
    return f(ciphertext)
}

function gocryptox_signer_sign(signer: GoCryptoSigner, digest: Bytes, opts: GoCryptoSignerOpts) -> Result<Bytes, Error> {
    return gocryptox_apply_sign(signer.sign, digest, opts)
}

function gocryptox_message_signer_public(signer: GoCryptoMessageSigner) -> GoCryptoPublicKey {
    return signer.signer.public
}

function gocryptox_message_signer_sign(signer: GoCryptoMessageSigner, digest: Bytes, opts: GoCryptoSignerOpts) -> Result<Bytes, Error> {
    return gocryptox_apply_sign(signer.signer.sign, digest, opts)
}

function gocryptox_message_signer_sign_message(signer: GoCryptoMessageSigner, message: Bytes, opts: GoCryptoSignerOpts) -> Result<Bytes, Error> {
    return gocryptox_apply_sign_message(signer.sign_message, message, opts)
}

function gocryptox_sign_message(signer: GoCryptoSigner, message: Bytes, opts: GoCryptoSignerOpts) -> Result<Bytes, Error> {
    if opts.hash != 0 then {
        let hashed = gocryptox_hash_sum(opts.hash, message)
        when hashed is {
            Result.ok(value: digest) => { return gocryptox_apply_sign(signer.sign, digest, opts) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return gocryptox_apply_sign(signer.sign, message, opts)
}

function gocryptox_decrypter_public(decrypter: GoCryptoDecrypter) -> GoCryptoPublicKey {
    return decrypter.public
}

function gocryptox_decrypter_decrypt(decrypter: GoCryptoDecrypter, message: Bytes, opts: GoCryptoDecrypterOpts) -> Result<Bytes, Error> {
    return gocryptox_apply_decrypt(decrypter.decrypt, message, opts)
}

function gocryptox_encapsulator_bytes(encapsulator: GoCryptoEncapsulator) -> Bytes {
    return encapsulator.key_bytes
}

function gocryptox_encapsulator_encapsulate(encapsulator: GoCryptoEncapsulator) -> Result<(Bytes, Bytes), Error> {
    return gocryptox_apply_encapsulate(encapsulator.encapsulate)
}

function gocryptox_decapsulator_encapsulator(decapsulator: GoCryptoDecapsulator) -> GoCryptoEncapsulator {
    return decapsulator.encapsulator
}

function gocryptox_decapsulator_decapsulate(decapsulator: GoCryptoDecapsulator, ciphertext: Bytes) -> Result<Bytes, Error> {
    return gocryptox_apply_decapsulate(decapsulator.decapsulate, ciphertext)
}

// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !(boringcrypto && linux && (amd64 || arm64) && !android && !msan && cgo)

// Translated from go1.27.5 src/crypto/internal/boring/notboring.go
module boring

import crypto
import crypto.cipher
import crypto.internal.boring.sig
import hash

const AVAILABLE = false

// unreachable marks code that should be unreachable
// when BoringCrypto is in use. It is a no-op without BoringCrypto.
export function unreachable() {
    sig::standard_crypto()
}

// unreachable_except_tests marks code that should be unreachable
// when BoringCrypto is in use. It is a no-op without BoringCrypto.
export function unreachable_except_tests() {
}

type RandReader = integer

export function (RandReader).read(b: [byte]) -> (integer, Error) {
    panic("boringcrypto: not available")
}

export const RAND_READER = 0 as RandReader

export function new_sha1() -> hash::Hash {
    panic("boringcrypto: not available")
}

export function new_sha224() -> hash::Hash {
    panic("boringcrypto: not available")
}

export function new_sha256() -> hash::Hash {
    panic("boringcrypto: not available")
}

export function new_sha384() -> hash::Hash {
    panic("boringcrypto: not available")
}

export function new_sha512() -> hash::Hash {
    panic("boringcrypto: not available")
}

export function sha1(_: [byte]) -> [byte; 20] {
    panic("boringcrypto: not available")
}

export function sha224(_: [byte]) -> [byte; 28] {
    panic("boringcrypto: not available")
}

export function sha256(_: [byte]) -> [byte; 32] {
    panic("boringcrypto: not available")
}

export function sha384(_: [byte]) -> [byte; 48] {
    panic("boringcrypto: not available")
}

export function sha512(_: [byte]) -> [byte; 64] {
    panic("boringcrypto: not available")
}

export function new_hmac(h: () -> hash::Hash, key: [byte]) -> hash::Hash {
    panic("boringcrypto: not available")
}

export function new_aes_cipher(key: [byte]) -> (cipher::Block, Error) {
    panic("boringcrypto: not available")
}

export function new_gcmtls(_: cipher::Block) -> (cipher::AEAD, Error) {
    panic("boringcrypto: not available")
}

export function new_gcmtls13(_: cipher::Block) -> (cipher::AEAD, Error) {
    panic("boringcrypto: not available")
}

export struct PublicKeyECDSA {
    _integer: integer,
}

export struct PrivateKeyECDSA {
    _integer: integer,
}

export function generate_key_ecdsa(curve: string) -> (BigInt, BigInt, BigInt, Error) {
    panic("boringcrypto: not available")
}

export function new_private_key_ecdsa(curve: string, x: BigInt, y: BigInt, d: BigInt) -> (&PrivateKeyECDSA, Error) {
    panic("boringcrypto: not available")
}

export function new_public_key_ecdsa(curve: string, x: BigInt, y: BigInt) -> (&PublicKeyECDSA, Error) {
    panic("boringcrypto: not available")
}

export function sign_marshal_ecdsa(priv: &PrivateKeyECDSA, hash: [byte]) -> ([byte], Error) {
    panic("boringcrypto: not available")
}

export function verify_ecdsa(pub: &PublicKeyECDSA, hash: [byte], sig: [byte]) -> boolean {
    panic("boringcrypto: not available")
}

export struct PublicKeyRSA {
    _integer: integer,
}

export struct PrivateKeyRSA {
    _integer: integer,
}

export function decrypt_rsaoaep(h: hash::Hash, mgf_hash: hash::Hash, priv: &PrivateKeyRSA, ciphertext: [byte], label: [byte]) -> ([byte], Error) {
    panic("boringcrypto: not available")
}

export function decrypt_rsapkcs1(priv: &PrivateKeyRSA, ciphertext: [byte]) -> ([byte], Error) {
    panic("boringcrypto: not available")
}

export function decrypt_rsa_no_padding(priv: &PrivateKeyRSA, ciphertext: [byte]) -> ([byte], Error) {
    panic("boringcrypto: not available")
}

export function encrypt_rsaoaep(h: hash::Hash, mgf_hash: hash::Hash, pub: &PublicKeyRSA, msg: [byte], label: [byte]) -> ([byte], Error) {
    panic("boringcrypto: not available")
}

export function encrypt_rsapkcs1(pub: &PublicKeyRSA, msg: [byte]) -> ([byte], Error) {
    panic("boringcrypto: not available")
}

export function encrypt_rsa_no_padding(pub: &PublicKeyRSA, msg: [byte]) -> ([byte], Error) {
    panic("boringcrypto: not available")
}

export function generate_key_rsa(bits: integer) -> (BigInt, BigInt, BigInt, BigInt, BigInt, BigInt, BigInt, BigInt, Error) {
    panic("boringcrypto: not available")
}

export function new_private_key_rsa(n: BigInt, e: BigInt, d: BigInt, p: BigInt, q: BigInt, dp: BigInt, dq: BigInt, qinv: BigInt) -> (&PrivateKeyRSA, Error) {
    panic("boringcrypto: not available")
}

export function new_public_key_rsa(n: BigInt, e: BigInt) -> (&PublicKeyRSA, Error) {
    panic("boringcrypto: not available")
}

export function sign_rsapkcs1v15(priv: &PrivateKeyRSA, h: crypto::Hash, hashed: [byte]) -> ([byte], Error) {
    panic("boringcrypto: not available")
}

export function sign_rsapss(priv: &PrivateKeyRSA, h: crypto::Hash, hashed: [byte], salt_len: integer) -> ([byte], Error) {
    panic("boringcrypto: not available")
}

export function verify_rsapkcs1v15(pub: &PublicKeyRSA, h: crypto::Hash, hashed: [byte], sig: [byte]) -> Error {
    panic("boringcrypto: not available")
}

export function verify_rsapss(pub: &PublicKeyRSA, h: crypto::Hash, hashed: [byte], sig: [byte], salt_len: integer) -> Error {
    panic("boringcrypto: not available")
}

export struct PublicKeyECDH {}

export struct PrivateKeyECDH {}

export function ecdh(_: &PrivateKeyECDH, _: &PublicKeyECDH) -> ([byte], Error) {
    panic("boringcrypto: not available")
}

export function generate_key_ecdh(_: string) -> (&PrivateKeyECDH, [byte], Error) {
    panic("boringcrypto: not available")
}

export function new_private_key_ecdh(_: string, _: [byte]) -> (&PrivateKeyECDH, Error) {
    panic("boringcrypto: not available")
}

export function new_public_key_ecdh(_: string, _: [byte]) -> (&PublicKeyECDH, Error) {
    panic("boringcrypto: not available")
}

export function (&PublicKeyECDH).bytes() -> [byte] {
    panic("boringcrypto: not available")
}

export function (&PrivateKeyECDH).public_key() -> (&PublicKeyECDH, Error) {
    panic("boringcrypto: not available")
}

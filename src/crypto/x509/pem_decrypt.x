// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/pem_decrypt.go
module x509

import crypto.aes
import crypto.cipher
import crypto.des
import crypto.md5
import encoding.hex
import encoding.pem
import errors
import io
import strings

export type PEMCipher = integer

export const PEM_CIPHER_DES: PEMCipher = 1

export const PEM_CIPHER3_DES: PEMCipher = 2

export const PEM_CIPHER_AES128: PEMCipher = 3

export const PEM_CIPHER_AES192: PEMCipher = 4

export const PEM_CIPHER_AES256: PEMCipher = 5

// Rfc1423Algo holds a method for enciphering a PEM block.
struct Rfc1423Algo {
    cipher: PEMCipher,
    name: string,
    cipher_func: ([byte]) -> (cipher::Block, Error),
    key_size: integer,
    block_size: integer,
}

// rfc1423_algos holds a slice of the possible ways to encrypt a PEM
// block. The ivSize numbers were taken from the OpenSSL source.
let mutable rfc1423_algos: [Rfc1423Algo] = [Rfc1423Algo {
    cipher: PEM_CIPHER_DES,
    name: "DES-CBC",
    cipher_func: des::new_cipher,
    key_size: 8,
    block_size: des::BLOCK_SIZE,
}, Rfc1423Algo {
    cipher: PEM_CIPHER3_DES,
    name: "DES-EDE3-CBC",
    cipher_func: des::new_triple_des_cipher,
    key_size: 24,
    block_size: des::BLOCK_SIZE,
}, Rfc1423Algo {
    cipher: PEM_CIPHER_AES128,
    name: "AES-128-CBC",
    cipher_func: aes::new_cipher,
    key_size: 16,
    block_size: aes::BLOCK_SIZE,
}, Rfc1423Algo {
    cipher: PEM_CIPHER_AES192,
    name: "AES-192-CBC",
    cipher_func: aes::new_cipher,
    key_size: 24,
    block_size: aes::BLOCK_SIZE,
}, Rfc1423Algo {
    cipher: PEM_CIPHER_AES256,
    name: "AES-256-CBC",
    cipher_func: aes::new_cipher,
    key_size: 32,
    block_size: aes::BLOCK_SIZE,
}]

// Rfc1423Algo.derive_key uses a key derivation function to stretch the password into a key
// with the number of bits our cipher requires. This algorithm was derived from
// the OpenSSL source.
function (c: Rfc1423Algo).derive_key(password: [byte], salt: [byte]) -> [byte] {
    let hash = md5::new()
    let out = ([byte])::with_length(c.key_size)
    let mutable digest: [byte] = nil
    {
        let mutable i = 0
        while i < out.length() {
            hash.reset()
            hash.write(digest)
            hash.write(password)
            hash.write(salt)
            digest = hash.sum(digest[..<0])
            out[i..].copy_from(digest)
            i += digest.length()
        }
    }
    return out
}

// is_encrypted_pem_block returns whether the PEM block is password encrypted
// according to RFC 1423.
// Deprecated: Legacy PEM encryption as specified in RFC 1423 is insecure by
// design. Since it does not authenticate the ciphertext, it is vulnerable to
// padding oracle attacks that can let an attacker recover the plaintext.
export function is_encrypted_pem_block(b: &pem::Block) -> boolean {
    let (_, ok) = b.headers["DEK-Info"]
    return ok
}

// incorrect_password_error is returned when an incorrect password is detected.
export let incorrect_password_error = errors::new("x509: decryption password incorrect")

// decrypt_pem_block takes a PEM block encrypted according to RFC 1423 and the
// password used to encrypt it and returns a slice of decrypted DER encoded
// bytes. It inspects the DEK-Info header to determine the algorithm used for
// decryption. If no DEK-Info header is present, an error is returned. If an
// incorrect password is detected an `incorrect_password_error` is returned. Because
// of deficiencies in the format, it's not always possible to detect an
// incorrect password. In these cases no error will be returned but the
// decrypted DER bytes will be random noise.
// Deprecated: Legacy PEM encryption as specified in RFC 1423 is insecure by
// design. Since it does not authenticate the ciphertext, it is vulnerable to
// padding oracle attacks that can let an attacker recover the plaintext.
export function decrypt_pem_block(b: &pem::Block, password: [byte]) -> ([byte], Error) {
    let (dek, mutable ok) = b.headers["DEK-Info"]
    if not ok {
        return (nil, errors::new("x509: no DEK-Info header in block"))
    }
    let mutable mode: string = ""
    let mutable hex_iv: string = ""
    (mode, hex_iv, ok) = strings::cut(dek, ",")
    if not ok {
        return (nil, errors::new("x509: malformed DEK-Info header"))
    }
    let ciph = cipher_by_name(mode)
    if ciph == nil {
        return (nil, errors::new("x509: unknown encryption mode"))
    }
    let (iv, mutable err) = hex::decode_string(hex_iv)
    if err != nil {
        return (nil, err)
    }
    if iv.length() != ciph.block_size {
        return (nil, errors::new("x509: incorrect IV size"))
    }
    let key = ciph.derive_key(password, iv[..<8])
    let mutable block: cipher::Block = nil
    (block, err) = ciph.cipher_func(key)
    if err != nil {
        return (nil, err)
    }
    if b.bytes.length() % block.block_size() != 0 {
        return (nil, errors::new("x509: encrypted PEM data is not a multiple of the block size"))
    }
    let data = ([byte])::with_length(b.bytes.length())
    let dec = cipher::new_cbc_decrypter(block, iv)
    dec.crypt_blocks(data, b.bytes)
    let dlen = data.length()
    if dlen == 0 or dlen % ciph.block_size != 0 {
        return (nil, errors::new("x509: invalid padding"))
    }
    let last = data[dlen - 1] as integer
    if dlen < last {
        return (nil, incorrect_password_error)
    }
    if last == 0 or last > ciph.block_size {
        return (nil, incorrect_password_error)
    }
    for val in data[dlen - last..] {
        if val as integer != last {
            return (nil, incorrect_password_error)
        }
    }
    return (data[..<dlen - last], nil)
}

// encrypt_pem_block returns a PEM block of the specified type holding the
// given DER encoded data encrypted with the specified algorithm and
// password according to RFC 1423.
// Deprecated: Legacy PEM encryption as specified in RFC 1423 is insecure by
// design. Since it does not authenticate the ciphertext, it is vulnerable to
// padding oracle attacks that can let an attacker recover the plaintext.
export function encrypt_pem_block(rand: io::Reader, block_type: string, data: [byte], password: [byte], alg: PEMCipher) -> (&pem::Block, Error) {
    let ciph = cipher_by_key(alg)
    if ciph == nil {
        return (nil, errors::new("x509: unknown encryption mode"))
    }
    let iv = ([byte])::with_length(ciph.block_size)
    {
        let (_, err) = io::read_full(rand, iv)
        if err != nil {
            return (nil, errors::new("x509: cannot generate IV: " + err.error()))
        }
    }
    let key = ciph.derive_key(password, iv[..<8])
    let (block, err) = ciph.cipher_func(key)
    if err != nil {
        return (nil, err)
    }
    let enc = cipher::new_cbc_encrypter(block, iv)
    let pad = ciph.block_size - data.length() % ciph.block_size
    let mutable encrypted = ([byte])::with_length_and_capacity(data.length(), data.length() + pad)
    encrypted.copy_from(data)
    {
        let mutable i = 0
        while i < pad {
            encrypted = encrypted.appending(pad as byte)
            i += 1
        }
    }
    enc.crypt_blocks(encrypted, encrypted)
    return (&pem::Block { type: block_type, headers: { "Proc-Type": "4,ENCRYPTED", "DEK-Info": ciph.name + "," + hex::encode_to_string(iv) }, bytes: encrypted }, nil)
}

function cipher_by_name(name: string) -> &Rfc1423Algo {
    for i in 0..<rfc1423_algos.length() {
        let alg = &rfc1423_algos[i]
        if alg.name == name {
            return alg
        }
    }
    return nil
}

function cipher_by_key(key: PEMCipher) -> &Rfc1423Algo {
    for i in 0..<rfc1423_algos.length() {
        let alg = &rfc1423_algos[i]
        if alg.cipher == key {
            return alg
        }
    }
    return nil
}

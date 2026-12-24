import aes
import bytes
import cipherx
import filesystem
import hex
import testing

function decode(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { testing.fail("hex: " + e.message) }
    }
    return bytes.new()
}

function main() {
    let key = decode("2b7e151628aed2a6abf7158809cf4f3c")
    let iv = decode("000102030405060708090a0b0c0d0e0f")
    when aes.new_cipher(key) is {
        Result.ok(value: block) => {
            when cipherx.new_cbc_block_mode(block, iv, false) is {
                Result.ok(value: enc_mode) => {
                    testing.equal(cipherx.block_mode_block_size(enc_mode), 16, "block mode block size")
                    let plain = decode("6bc1bee22e409f96e93d7e117393172a")
                    when cipherx.block_mode_crypt_blocks(enc_mode, plain) is {
                        Result.ok(value: ct) => {
                            testing.equal(hex.encode(ct), "7649abac8119b246cee98e9b12e9197d", "cbc encrypt vector")
                            when cipherx.new_cbc_block_mode(block, iv, true) is {
                                Result.ok(value: dec_mode) => {
                                    when cipherx.block_mode_crypt_blocks(dec_mode, ct) is {
                                        Result.ok(value: pt) => { testing.equal(hex.encode(pt), "6bc1bee22e409f96e93d7e117393172a", "cbc decrypt vector") }
                                        Result.error(problem: e) => { testing.fail(e.message) }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    when cipherx.block_mode_crypt_blocks(enc_mode, decode("0011")) is {
                        Result.ok(value: x) => { testing.fail("partial block accepted") }
                        Result.error(problem: e) => { }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let ctr_iv = decode("f0f1f2f3f4f5f6f7f8f9fafbfcfdfeff")
            when cipherx.new_ctr_stream(block, ctr_iv) is {
                Result.ok(value: stream) => {
                    let plain = decode("6bc1bee22e409f96e93d7e117393172a")
                    when cipherx.stream_xor(stream, plain) is {
                        Result.ok(value: ct) => {
                            testing.equal(hex.encode(ct), "874d6191b620e3261bef6864990db6ce", "ctr stream vector")
                            when cipherx.stream_xor(stream, decode("ae2d8a571e03ac9c9eb76fac45af8e51")) is {
                                Result.ok(value: ct2) => { testing.equal(hex.encode(ct2), "9806f66b7970fdff8617187bb9fffdff", "ctr stream second block") }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            // StreamWriter/StreamReader over a real temporary file.
            when filesystem.temporary_file() is {
                Result.ok(value: path) => {
                    when filesystem.open(path, read: false, write: true, create: true, truncate: true) is {
                        Result.ok(value: out_file) => {
                            when cipherx.new_ctr_stream(block, ctr_iv) is {
                                Result.ok(value: wstream) => {
                                    let mutable writer = CipherStreamWriter(w: out_file.handle, s: wstream, closed: false, err: none)
                                    when cipherx.stream_writer_write(writer, decode("6bc1bee22e409f96e93d7e117393172a")) is {
                                        Result.ok(value: n) => {
                                            testing.equal(n, 16, "writer wrote 16")
                                            when cipherx.stream_writer_close(writer) is {
                                                Result.ok(value: u) => { }
                                                Result.error(problem: e) => { testing.fail(e.message) }
                                            }
                                        }
                                        Result.error(problem: e) => { testing.fail(e.message) }
                                    }
                                    when filesystem.read_bytes(path) is {
                                        Result.ok(value: raw) => {
                                            testing.equal(hex.encode(raw), "874d6191b620e3261bef6864990db6ce", "writer output ciphertext")
                                            when filesystem.open(path, read: true) is {
                                                Result.ok(value: in_file) => {
                                                    when cipherx.new_ctr_stream(block, ctr_iv) is {
                                                        Result.ok(value: rstream) => {
                                                            let mutable reader = CipherStreamReader(r: in_file.handle, s: rstream)
                                                            when cipherx.stream_reader_read(reader, 16) is {
                                                                Result.ok(value: plain_out) => {
                                                                    testing.equal(hex.encode(plain_out), "6bc1bee22e409f96e93d7e117393172a", "reader decrypt")
                                                                }
                                                                Result.error(problem: e) => { testing.fail(e.message) }
                                                            }
                                                            filesystem.file_close(in_file)
                                                        }
                                                        Result.error(problem: e) => { testing.fail(e.message) }
                                                    }
                                                }
                                                Result.error(problem: e) => { testing.fail(e.message) }
                                            }
                                        }
                                        Result.error(problem: e) => { testing.fail(e.message) }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    filesystem.remove_file(path)
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // NewGCMWithRandomNonce wrapper.
    when aes.new_cipher(key) is {
        Result.ok(value: block) => {
            when aes.new_gcm_with_random_nonce(block) is {
                Result.ok(value: rng_aead) => {
                    testing.equal(aes.random_nonce_aead_nonce_size(rng_aead), 0, "random nonce size")
                    testing.equal(aes.random_nonce_aead_overhead(rng_aead), 28, "random nonce overhead")
                    let msg = bytes.from_string("nonce test")
                    let aad = bytes.from_string("aad")
                    when aes.random_nonce_aead_seal(rng_aead, msg, aad) is {
                        Result.ok(value: sealed) => {
                            testing.equal(bytes.length(sealed), bytes.length(msg) + 28, "sealed length")
                            when aes.random_nonce_aead_open(rng_aead, sealed, aad) is {
                                Result.ok(value: opened) => { testing.equal(hex.encode(opened), hex.encode(msg), "random nonce open") }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            when aes.random_nonce_aead_open(rng_aead, sealed, bytes.from_string("bad")) is {
                                Result.ok(value: x) => { testing.fail("bad aad accepted") }
                                Result.error(problem: e) => { }
                            }
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("cipherx ok")
}

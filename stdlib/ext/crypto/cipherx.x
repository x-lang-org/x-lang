// X standard library: cipher BlockMode and stream wrappers (module cipherx)
//
// Implements a CBC BlockMode over an arbitrary 16-byte block cipher, an
// AES-CTR Stream, and io-handle StreamReader/StreamWriter wrappers.

module cipherx

import aes
import bytes
import errors
import io

record CipherBlockMode {
    block: Block,
    iv: Bytes,
    decrypt: boolean,
}

record CipherStream {
    block: Block,
    counter: Bytes,
    key_stream: Bytes,
    position: integer,
}

record CipherStreamReader {
    r: integer,
    s: CipherStream,
}

record CipherStreamWriter {
    w: integer,
    s: CipherStream,
    closed: boolean,
    err: Option<Error>,
}

function cipherx_new_cbc_block_mode(block: Block, iv: Bytes, decrypt: boolean) -> Result<CipherBlockMode, Error> {
    if bytes.length(iv) != 16 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cipher: invalid IV length"))
    }
    return Result.ok(value: CipherBlockMode(block: block, iv: bytes.copy(iv), decrypt: decrypt))
}

function cipherx_block_mode_block_size(mode: CipherBlockMode) -> integer {
    return 16
}

function cipherx_xor_16(first: Bytes, second: Bytes) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < 16 {
        bytes.append(out, (_runtime_bytes_get(first, i) ^ _runtime_bytes_get(second, i)) & 255)
        i += 1
    }
    return out
}

function cipherx_block_mode_crypt_blocks(mode: CipherBlockMode, src: Bytes) -> Result<Bytes, Error> {
    let count = bytes.length(src)
    if count % 16 != 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cipher: input not full blocks"))
    }
    let out = bytes.new()
    let mutable previous = bytes.copy(mode.iv)
    let mutable offset = 0
    while offset < count {
        let block_in = bytes.slice(src, offset, offset + 16)
        if mode.decrypt then {
            let decrypted_result = aes.decrypt_block(mode.block, block_in)
            when decrypted_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: decrypted) => {
                    let plain = cipherx_xor_16(decrypted, previous)
                    bytes.append_bytes(out, plain)
                    previous = block_in
                }
            }
        } else {
            let xored = cipherx_xor_16(block_in, previous)
            let encrypted_result = aes.encrypt_block(mode.block, xored)
            when encrypted_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: encrypted) => {
                    bytes.append_bytes(out, encrypted)
                    previous = encrypted
                }
            }
        }
        offset += 16
    }
    return Result.ok(value: out)
}

function cipherx_new_ctr_stream(block: Block, iv: Bytes) -> Result<CipherStream, Error> {
    if bytes.length(iv) != 16 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cipher: invalid IV length"))
    }
    let mutable empty_keystream = bytes.new()
    return Result.ok(value: CipherStream(block: block, counter: bytes.copy(iv), key_stream: empty_keystream, position: 0))
}

function cipherx_stream_xor(mutable stream: CipherStream, input: Bytes) -> Result<Bytes, Error> {
    let out = bytes.new()
    let mutable i = 0
    while i < bytes.length(input) {
        if stream.position >= bytes.length(stream.key_stream) then {
            let block_result = aes.encrypt_block(stream.block, stream.counter)
            when block_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: block_bytes) => {
                    stream.key_stream = block_bytes
                    stream.position = 0
                }
            }
            aes.inc128(stream.counter)
        }
        let stream_byte = _runtime_bytes_get(stream.key_stream, stream.position) & 255
        bytes.append(out, ((_runtime_bytes_get(input, i) & 255) ^ stream_byte))
        stream.position += 1
        i += 1
    }
    return Result.ok(value: out)
}

function cipherx_stream_reader_read(mutable reader: CipherStreamReader, count: integer) -> Result<Bytes, Error> {
    if count <= 0 then {
        return Result.ok(value: bytes.new())
    }
    let input = io.read(reader.r, count)
    when input is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: data) => {
            if bytes.length(data) == 0 then {
                return Result.ok(value: data)
            }
            return cipherx_stream_xor(reader.s, data)
        }
    }
    return Result.ok(value: bytes.new())
}

function cipherx_stream_writer_write(mutable writer: CipherStreamWriter, data: Bytes) -> Result<integer, Error> {
    if writer.closed then {
        let err = errors.new(kind: ErrorKind.invalid_input, message: "cipher: write on closed writer")
        writer.err = Option.some(value: err)
        return Result.error(problem: err)
    }
    let encrypted = cipherx_stream_xor(writer.s, data)
    when encrypted is {
        Result.error(problem: e) => {
            writer.err = Option.some(value: e)
            return Result.error(problem: e)
        }
        Result.ok(value: out) => {
            let written = io.write(writer.w, out)
            when written is {
                Result.error(problem: e) => {
                    writer.err = Option.some(value: e)
                    return Result.error(problem: e)
                }
                Result.ok(value: n) => { return Result.ok(value: n) }
            }
        }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cipher: write failed"))
}

function cipherx_stream_writer_close(mutable writer: CipherStreamWriter) -> Result<unit, Error> {
    if writer.closed then {
        return Result.ok(value: ())
    }
    writer.closed = true
    let closed = io.close(writer.w)
    when closed is {
        Result.error(problem: e) => {
            writer.err = Option.some(value: e)
            return Result.error(problem: e)
        }
        Result.ok(value: u) => { return Result.ok(value: ()) }
    }
    return Result.ok(value: ())
}

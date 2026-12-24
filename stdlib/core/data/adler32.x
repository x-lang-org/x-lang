// Adler-32 checksum helpers (Go hash/adler32).

module adler32

import bytes
import hash

constant ADLER32_SIZE = 4

function adler32_checksum(data: Bytes) -> integer {
    return hash.adler32(data)
}

function adler32_new() -> integer {
    return 1
}

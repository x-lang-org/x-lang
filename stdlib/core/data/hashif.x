// X standard library: Go hash interfaces (module hashif)
//
// Callback-driven capability records implementing hash.Hash / Hash32 /
// Hash64 / XOF / Cloner over the streaming hash state (FNV-1a 64 by default,
// 32-bit truncated for Hash32).  Each state accumulates bytes and produces the
// standard Sum / Sum32 / Sum64 results and writes into a caller buffer; XOF
// reads extend beyond 8 bytes by hashing data with a little-endian block
// counter (block 0 remains the plain FNV-1a 64 digest).

module hashif

import bytes
import hash

record HashState {
    data: Bytes,
    block_size: integer,
    size: integer,
}

record Hash32State {
    data: Bytes,
    block_size: integer,
    size: integer,
}

record Hash64State {
    data: Bytes,
    block_size: integer,
    size: integer,
}

record XofState {
    data: Bytes,
    block_size: integer,
    read_pos: integer,
}

record Cloner {
    source: HashState,
}

function hashif_hash_block_size(state: HashState) -> integer { return state.block_size }
function hashif_hash_size(state: HashState) -> integer { return state.size }

function hashif_hash_reset(mutable state: HashState) {
    state.data = bytes.new()
}

function hashif_hash_write(mutable state: HashState, data: Bytes) -> Result<integer, Error> {
    bytes.append_bytes(state.data, data)
    return Result.ok(value: bytes.length(data))
}

function hashif_hash_sum(state: HashState) -> Bytes {
    let value = hash_fnv1a_64_value(state.data)
    let out = bytes.new()
    let mutable v = value
    let mutable i = 0
    while i < 8 {
        bytes.append(out, v & 255)
        v = v >> 8
        i += 1
    }
    if state.size > 0 and bytes.length(out) > state.size then {
        return bytes.slice(out, 0, state.size)
    }
    return out
}

function hash_fnv1a_64_value(data: Bytes) -> integer {
    return hash.fnv1a_64(data)
}

function hashif_hash32_block_size(state: Hash32State) -> integer { return state.block_size }
function hashif_hash32_size(state: Hash32State) -> integer { return state.size }
function hashif_hash32_reset(mutable state: Hash32State) {
    state.data = bytes.new()
}
function hashif_hash32_write(mutable state: Hash32State, data: Bytes) -> Result<integer, Error> {
    bytes.append_bytes(state.data, data)
    return Result.ok(value: bytes.length(data))
}
function hashif_hash32_sum32(state: Hash32State) -> integer {
    let value = hash_fnv1a_64_value(state.data)
    return value & 0xffffffff
}
function hashif_hash32_sum(state: Hash32State) -> Bytes {
    let value = hashif_hash32_sum32(state)
    let out = bytes.new()
    bytes.append(out, value & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 24) & 255)
    return out
}

function hashif_hash64_block_size(state: Hash64State) -> integer { return state.block_size }
function hashif_hash64_size(state: Hash64State) -> integer { return state.size }
function hashif_hash64_reset(mutable state: Hash64State) {
    state.data = bytes.new()
}
function hashif_hash64_write(mutable state: Hash64State, data: Bytes) -> Result<integer, Error> {
    bytes.append_bytes(state.data, data)
    return Result.ok(value: bytes.length(data))
}
function hashif_hash64_sum64(state: Hash64State) -> integer {
    return hash_fnv1a_64_value(state.data)
}
function hashif_hash64_sum(state: Hash64State) -> Bytes {
    let value = hashif_hash64_sum64(state)
    let out = bytes.new()
    let mutable v = value
    let mutable i = 0
    while i < 8 {
        bytes.append(out, v & 255)
        v = v >> 8
        i += 1
    }
    return out
}

function hashif_xof_write(mutable state: XofState, data: Bytes) -> Result<integer, Error> {
    bytes.append_bytes(state.data, data)
    return Result.ok(value: bytes.length(data))
}

// Block 0 is the FNV-1a 64 digest of the written data (preserving the
// historical 8-byte output); later blocks re-hash the data with an appended
// little-endian block counter so XOF reads can extend to any length.
function hashif_xof_block(state: XofState, block_index: integer) -> integer {
    if block_index == 0 then { return hash_fnv1a_64_value(state.data) }
    let combined = bytes.copy(state.data)
    let mutable value = block_index
    let mutable index = 0
    while index < 8 {
        bytes.append(combined, value & 255)
        value = value >> 8
        index += 1
    }
    return hash_fnv1a_64_value(combined)
}

function hashif_xof_read(mutable state: XofState, out: Bytes) -> Result<integer, Error> {
    let count = bytes.length(out)
    let mutable i = 0
    let mutable current_block = -1
    let mutable digest = 0
    while i < count {
        let stream_pos = state.read_pos + i
        let block = stream_pos / 8
        let offset = stream_pos % 8
        if block != current_block then {
            current_block = block
            digest = hashif_xof_block(state, block)
        }
        bytes.set(out, i, (digest >> (8 * offset)) & 255)
        i += 1
    }
    state.read_pos += count
    return Result.ok(value: count)
}

function hashif_cloner_clone(cloner: Cloner) -> HashState {
    return HashState(data: bytes.copy(cloner.source.data), block_size: cloner.source.block_size, size: cloner.source.size)
}
function hashif_cloner_block_size(cloner: Cloner) -> integer { return cloner.source.block_size }
function hashif_cloner_size(cloner: Cloner) -> integer { return cloner.source.size }
function hashif_cloner_reset(mutable cloner: Cloner) {
    cloner.source.data = bytes.new()
}
function hashif_cloner_write(mutable cloner: Cloner, data: Bytes) -> Result<integer, Error> {
    return hashif_hash_write(cloner.source, data)
}
function hashif_cloner_sum(cloner: Cloner) -> Bytes {
    return hashif_hash_sum(cloner.source)
}

function hashif_new_hash() -> HashState {
    return HashState(data: bytes.new(), block_size: 64, size: 8)
}
function hashif_new_hash32() -> Hash32State {
    return Hash32State(data: bytes.new(), block_size: 64, size: 4)
}
function hashif_new_hash64() -> Hash64State {
    return Hash64State(data: bytes.new(), block_size: 64, size: 8)
}
function hashif_new_xof() -> XofState {
    return XofState(data: bytes.new(), block_size: 64, read_pos: 0)
}
function hashif_new_cloner(state: HashState) -> Cloner {
    return Cloner(source: state)
}

function hashif_hash_sum32(state: HashState) -> integer {
    return hash_fnv1a_64_value(state.data) & 0xffffffff
}

function hashif_hash_sum64(state: HashState) -> integer {
    return hash_fnv1a_64_value(state.data)
}

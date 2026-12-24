// X standard library: Go hash interfaces (module hashif)
//
// Callback-driven capability records implementing hash.Hash / Hash32 /
// Hash64 / XOF / Cloner over the streaming hash state (FNV-1a 64 by default,
// 32-bit truncated for Hash32).  Each state accumulates bytes and produces the
// standard Sum / Sum32 / Sum64 results and writes into a caller buffer.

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
function hashif_xof_read(mutable state: XofState, out: Bytes) -> Result<integer, Error> {
    let digest = hash_fnv1a_64_value(state.data)
    let mutable count = bytes.length(out)
    if count > 8 then { count = 8 }
    let mutable offset = state.read_pos % 8
    if offset < 0 then { offset += 8 }
    let mutable i = 0
    while i < count {
        let stream_pos = (offset + i) % 8
        _runtime_bytes_set(out, i, (digest >> (8 * stream_pos)) & 255)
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

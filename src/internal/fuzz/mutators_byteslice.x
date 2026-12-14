// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/fuzz/mutators_byteslice.go
module fuzz

// byte_slice_remove_bytes removes a random chunk of bytes from b.
function byte_slice_remove_bytes(mutable m: &Mutator, mutable b: [byte]) -> [byte] {
    if b.length() <= 1 {
        return nil
    }
    let pos0 = m.rand(b.length())
    let pos1 = pos0 + m.choose_len(b.length() - pos0)
    b[pos0..].copy_from(b[pos1..])
    b = b[..<b.length() - (pos1 - pos0)]
    return b
}

// byte_slice_insert_random_bytes inserts a chunk of random bytes into b at a random
// position.
function byte_slice_insert_random_bytes(mutable m: &Mutator, mutable b: [byte]) -> [byte] {
    let pos = m.rand(b.length() + 1)
    let n = m.choose_len(1024)
    if b.length() + n >= b.capacity() {
        return nil
    }
    b = b[..<b.length() + n]
    b[pos + n..].copy_from(b[pos..])
    {
        let mutable i = 0
        while i < n {
            b[pos + i] = m.rand(256) as byte
            i += 1
        }
    }
    return b
}

// byte_slice_duplicate_bytes duplicates a chunk of bytes in b and inserts it into
// a random position.
function byte_slice_duplicate_bytes(mutable m: &Mutator, mutable b: [byte]) -> [byte] {
    if b.length() <= 1 {
        return nil
    }
    let src = m.rand(b.length())
    let mutable dst = m.rand(b.length())
    while dst == src {
        dst = m.rand(b.length())
    }
    let n = m.choose_len(b.length() - src)
    if b.length() + n * 2 >= b.capacity() {
        return nil
    }
    let end = b.length()
    b = b[..<end + n * 2]
    b[end + n..].copy_from(b[src..<src + n])
    b[dst + n..<end + n].copy_from(b[dst..<end])
    b[dst..].copy_from(b[end + n..])
    b = b[..<end + n]
    return b
}

// byte_slice_overwrite_bytes overwrites a chunk of b with another chunk of b.
function byte_slice_overwrite_bytes(mutable m: &Mutator, b: [byte]) -> [byte] {
    if b.length() <= 1 {
        return nil
    }
    let src = m.rand(b.length())
    let mutable dst = m.rand(b.length())
    while dst == src {
        dst = m.rand(b.length())
    }
    let n = m.choose_len(b.length() - src - 1)
    b[dst..].copy_from(b[src..<src + n])
    return b
}

// byte_slice_bit_flip flips a random bit in a random byte in b.
function byte_slice_bit_flip(mutable m: &Mutator, mutable b: [byte]) -> [byte] {
    if b.length() == 0 {
        return nil
    }
    let pos = m.rand(b.length())
    b[pos] ^= 1 << (m.rand(8) as uint)
    return b
}

// byte_slice_xor_byte XORs a random byte in b with a random value.
function byte_slice_xor_byte(mutable m: &Mutator, mutable b: [byte]) -> [byte] {
    if b.length() == 0 {
        return nil
    }
    let pos = m.rand(b.length())
    b[pos] ^= (1 + m.rand(255)) as byte
    return b
}

// byte_slice_swap_byte swaps two random bytes in b.
function byte_slice_swap_byte(mutable m: &Mutator, mutable b: [byte]) -> [byte] {
    if b.length() <= 1 {
        return nil
    }
    let src = m.rand(b.length())
    let mutable dst = m.rand(b.length())
    while dst == src {
        dst = m.rand(b.length())
    }
    (b[src], b[dst]) = (b[dst], b[src])
    return b
}

// byte_slice_arithmetic_uint8 adds/subtracts from a random byte in b.
function byte_slice_arithmetic_uint8(mutable m: &Mutator, mutable b: [byte]) -> [byte] {
    if b.length() == 0 {
        return nil
    }
    let pos = m.rand(b.length())
    let v = (m.rand(35) + 1) as byte
    if m.r.bool() {
        b[pos] += v
    } else {
        b[pos] -= v
    }
    return b
}

// byte_slice_arithmetic_uint16 adds/subtracts from a random uint16 in b.
function byte_slice_arithmetic_uint16(mutable m: &Mutator, b: [byte]) -> [byte] {
    if b.length() < 2 {
        return nil
    }
    let mutable v = (m.rand(35) + 1) as uint16
    if m.r.bool() {
        v = 0 - v
    }
    let pos = m.rand(b.length() - 1)
    let enc = m.rand_byte_order()
    enc.put_uint16(b[pos..], enc.uint16(b[pos..]) + v)
    return b
}

// byte_slice_arithmetic_uint32 adds/subtracts from a random uint32 in b.
function byte_slice_arithmetic_uint32(mutable m: &Mutator, b: [byte]) -> [byte] {
    if b.length() < 4 {
        return nil
    }
    let mutable v = (m.rand(35) + 1) as uint32
    if m.r.bool() {
        v = 0 - v
    }
    let pos = m.rand(b.length() - 3)
    let enc = m.rand_byte_order()
    enc.put_uint32(b[pos..], enc.uint32(b[pos..]) + v)
    return b
}

// byte_slice_arithmetic_uint64 adds/subtracts from a random uint64 in b.
function byte_slice_arithmetic_uint64(mutable m: &Mutator, b: [byte]) -> [byte] {
    if b.length() < 8 {
        return nil
    }
    let mutable v = (m.rand(35) + 1) as uint64
    if m.r.bool() {
        v = 0 - v
    }
    let pos = m.rand(b.length() - 7)
    let enc = m.rand_byte_order()
    enc.put_uint64(b[pos..], enc.uint64(b[pos..]) + v)
    return b
}

// byte_slice_overwrite_interesting_uint8 overwrites a random byte in b with an interesting
// value.
function byte_slice_overwrite_interesting_uint8(mutable m: &Mutator, mutable b: [byte]) -> [byte] {
    if b.length() == 0 {
        return nil
    }
    let pos = m.rand(b.length())
    b[pos] = interesting8[m.rand(interesting8.length())] as byte
    return b
}

// byte_slice_overwrite_interesting_uint16 overwrites a random uint16 in b with an interesting
// value.
function byte_slice_overwrite_interesting_uint16(mutable m: &Mutator, b: [byte]) -> [byte] {
    if b.length() < 2 {
        return nil
    }
    let pos = m.rand(b.length() - 1)
    let v = interesting16[m.rand(interesting16.length())] as uint16
    m.rand_byte_order().put_uint16(b[pos..], v)
    return b
}

// byte_slice_overwrite_interesting_uint32 overwrites a random uint16 in b with an interesting
// value.
function byte_slice_overwrite_interesting_uint32(mutable m: &Mutator, b: [byte]) -> [byte] {
    if b.length() < 4 {
        return nil
    }
    let pos = m.rand(b.length() - 3)
    let v = interesting32[m.rand(interesting32.length())] as uint32
    m.rand_byte_order().put_uint32(b[pos..], v)
    return b
}

// byte_slice_insert_constant_bytes inserts a chunk of constant bytes into a random position in b.
function byte_slice_insert_constant_bytes(mutable m: &Mutator, mutable b: [byte]) -> [byte] {
    if b.length() <= 1 {
        return nil
    }
    let dst = m.rand(b.length())
    let n = m.choose_len(4096)
    if b.length() + n >= b.capacity() {
        return nil
    }
    b = b[..<b.length() + n]
    b[dst + n..].copy_from(b[dst..])
    let rb = m.rand(256) as byte
    {
        let mutable i = dst
        while i < dst + n {
            b[i] = rb
            i += 1
        }
    }
    return b
}

// byte_slice_overwrite_constant_bytes overwrites a chunk of b with constant bytes.
function byte_slice_overwrite_constant_bytes(mutable m: &Mutator, mutable b: [byte]) -> [byte] {
    if b.length() <= 1 {
        return nil
    }
    let dst = m.rand(b.length())
    let n = m.choose_len(b.length() - dst)
    let rb = m.rand(256) as byte
    {
        let mutable i = dst
        while i < dst + n {
            b[i] = rb
            i += 1
        }
    }
    return b
}

// byte_slice_shuffle_bytes shuffles a chunk of bytes in b.
function byte_slice_shuffle_bytes(mutable m: &Mutator, mutable b: [byte]) -> [byte] {
    if b.length() <= 1 {
        return nil
    }
    let dst = m.rand(b.length())
    let n = m.choose_len(b.length() - dst)
    if n <= 2 {
        return nil
    }
    {
        let mutable i = n - 1
        while i > 0 {
            let j = m.rand(i + 1)
            (b[dst + i], b[dst + j]) = (b[dst + j], b[dst + i])
            i -= 1
        }
    }
    return b
}

// byte_slice_swap_bytes swaps two chunks of bytes in b.
function byte_slice_swap_bytes(mutable m: &Mutator, mutable b: [byte]) -> [byte] {
    if b.length() <= 1 {
        return nil
    }
    let src = m.rand(b.length())
    let mutable dst = m.rand(b.length())
    while dst == src {
        dst = m.rand(b.length())
    }
    let mutable max = dst
    if src > max {
        max = src
    }
    let n = m.choose_len(b.length() - max - 1)
    if (src > dst and dst + n >= src) or (dst > src and src + n >= dst) {
        return nil
    }
    if b.length() + n >= b.capacity() {
        return nil
    }
    let end = b.length()
    b = b[..<end + n]
    b[end..].copy_from(b[dst..<dst + n])
    b[dst..].copy_from(b[src..<src + n])
    b[src..].copy_from(b[end..])
    b = b[..<end]
    return b
}

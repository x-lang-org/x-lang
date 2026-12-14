// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/memcombine.x
module codegen

import encoding.binary
import runtime

function load_le64(b: [byte]) -> uint64 {
    return binary::little_endian.uint64(b)
}

function load_le64_idx(b: [byte], idx: integer) -> uint64 {
    return binary::little_endian.uint64(b[idx..])
}

function load_le32(b: [byte]) -> uint32 {
    return binary::little_endian.uint32(b)
}

function load_le32_idx(b: [byte], idx: integer) -> uint32 {
    return binary::little_endian.uint32(b[idx..])
}

function load_le16(b: [byte]) -> uint16 {
    return binary::little_endian.uint16(b)
}

function load_le16_idx(b: [byte], idx: integer) -> uint16 {
    return binary::little_endian.uint16(b[idx..])
}

function load_be64(b: [byte]) -> uint64 {
    return binary::big_endian.uint64(b)
}

function load_be64_idx(b: [byte], idx: integer) -> uint64 {
    return binary::big_endian.uint64(b[idx..])
}

function load_be32(b: [byte]) -> uint32 {
    return binary::big_endian.uint32(b)
}

function load_be32_idx(b: [byte], idx: integer) -> uint32 {
    return binary::big_endian.uint32(b[idx..])
}

function load_be16(b: [byte]) -> uint16 {
    return binary::big_endian.uint16(b)
}

function load_be16_idx(b: [byte], idx: integer) -> uint16 {
    return binary::big_endian.uint16(b[idx..])
}

function load_le_byte2_uint16(s: [byte]) -> uint16 {
    return (s[0] as uint16) | ((s[1] as uint16) << 8)
}

function load_le_byte2_uint16_inv(s: [byte]) -> uint16 {
    return ((s[1] as uint16) << 8) | (s[0] as uint16)
}

function load_le_byte4_uint32(s: [byte]) -> uint32 {
    return (s[0] as uint32) | ((s[1] as uint32) << 8) | ((s[2] as uint32) << 16) | ((s[3] as uint32) << 24)
}

function load_le_byte4_uint32_inv(s: [byte]) -> uint32 {
    return ((s[3] as uint32) << 24) | ((s[2] as uint32) << 16) | ((s[1] as uint32) << 8) | (s[0] as uint32)
}

function load_le_byte8_uint64(s: [byte]) -> uint64 {
    return (s[0] as uint64) | ((s[1] as uint64) << 8) | ((s[2] as uint64) << 16) | ((s[3] as uint64) << 24) | ((s[4] as uint64) << 32) | ((s[5] as uint64) << 40) | ((s[6] as uint64) << 48) | ((s[7] as uint64) << 56)
}

function load_le_byte8_uint64_inv(s: [byte]) -> uint64 {
    return ((s[7] as uint64) << 56) | ((s[6] as uint64) << 48) | ((s[5] as uint64) << 40) | ((s[4] as uint64) << 32) | ((s[3] as uint64) << 24) | ((s[2] as uint64) << 16) | ((s[1] as uint64) << 8) | (s[0] as uint64)
}

function load_be_byte2_uint16(s: [byte]) -> uint16 {
    return ((s[0] as uint16) << 8) | (s[1] as uint16)
}

function load_be_byte2_uint16_inv(s: [byte]) -> uint16 {
    return (s[1] as uint16) | ((s[0] as uint16) << 8)
}

function load_be_byte4_uint32(s: [byte]) -> uint32 {
    return ((s[0] as uint32) << 24) | ((s[1] as uint32) << 16) | ((s[2] as uint32) << 8) | (s[3] as uint32)
}

function load_be_byte4_uint32_inv(s: [byte]) -> uint32 {
    return (s[3] as uint32) | ((s[2] as uint32) << 8) | ((s[1] as uint32) << 16) | ((s[0] as uint32) << 24)
}

function load_be_byte8_uint64(s: [byte]) -> uint64 {
    return ((s[0] as uint64) << 56) | ((s[1] as uint64) << 48) | ((s[2] as uint64) << 40) | ((s[3] as uint64) << 32) | ((s[4] as uint64) << 24) | ((s[5] as uint64) << 16) | ((s[6] as uint64) << 8) | (s[7] as uint64)
}

function load_be_byte8_uint64_inv(s: [byte]) -> uint64 {
    return (s[7] as uint64) | ((s[6] as uint64) << 8) | ((s[5] as uint64) << 16) | ((s[4] as uint64) << 24) | ((s[3] as uint64) << 32) | ((s[2] as uint64) << 40) | ((s[1] as uint64) << 48) | ((s[0] as uint64) << 56)
}

function load_le_byte2_uint16_idx(s: [byte], idx: integer) -> uint16 {
    return (s[idx] as uint16) | ((s[idx + 1] as uint16) << 8)
}

function load_le_byte2_uint16_idx_inv(s: [byte], idx: integer) -> uint16 {
    return ((s[idx + 1] as uint16) << 8) | (s[idx] as uint16)
}

function load_le_byte4_uint32_idx(s: [byte], idx: integer) -> uint32 {
    return (s[idx] as uint32) | ((s[idx + 1] as uint32) << 8) | ((s[idx + 2] as uint32) << 16) | ((s[idx + 3] as uint32) << 24)
}

function load_le_byte4_uint32_idx_inv(s: [byte], idx: integer) -> uint32 {
    return ((s[idx + 3] as uint32) << 24) | ((s[idx + 2] as uint32) << 16) | ((s[idx + 1] as uint32) << 8) | (s[idx] as uint32)
}

function load_le_byte8_uint64_idx(s: [byte], idx: integer) -> uint64 {
    return (s[idx] as uint64) | ((s[idx + 1] as uint64) << 8) | ((s[idx + 2] as uint64) << 16) | ((s[idx + 3] as uint64) << 24) | ((s[idx + 4] as uint64) << 32) | ((s[idx + 5] as uint64) << 40) | ((s[idx + 6] as uint64) << 48) | ((s[idx + 7] as uint64) << 56)
}

function load_le_byte8_uint64_idx_inv(s: [byte], idx: integer) -> uint64 {
    return ((s[idx + 7] as uint64) << 56) | ((s[idx + 6] as uint64) << 48) | ((s[idx + 5] as uint64) << 40) | ((s[idx + 4] as uint64) << 32) | ((s[idx + 3] as uint64) << 24) | ((s[idx + 2] as uint64) << 16) | ((s[idx + 1] as uint64) << 8) | (s[idx] as uint64)
}

function load_be_byte2_uint16_idx(s: [byte], idx: integer) -> uint16 {
    return ((s[idx] as uint16) << 8) | (s[idx + 1] as uint16)
}

function load_be_byte2_uint16_idx_inv(s: [byte], idx: integer) -> uint16 {
    return (s[idx + 1] as uint16) | ((s[idx] as uint16) << 8)
}

function load_be_byte4_uint32_idx(s: [byte], idx: integer) -> uint32 {
    return ((s[idx] as uint32) << 24) | ((s[idx + 1] as uint32) << 16) | ((s[idx + 2] as uint32) << 8) | (s[idx + 3] as uint32)
}

function load_be_byte8_uint64_idx(s: [byte], idx: integer) -> uint64 {
    return ((s[idx] as uint64) << 56) | ((s[idx + 1] as uint64) << 48) | ((s[idx + 2] as uint64) << 40) | ((s[idx + 3] as uint64) << 32) | ((s[idx + 4] as uint64) << 24) | ((s[idx + 5] as uint64) << 16) | ((s[idx + 6] as uint64) << 8) | (s[idx + 7] as uint64)
}

function load_le_byte2_uint16_idx2(s: [byte], idx: integer) -> uint16 {
    return (s[idx << 1] as uint16) | ((s[(idx << 1) + 1] as uint16) << 8)
}

function load_le_byte2_uint16_idx2_inv(s: [byte], idx: integer) -> uint16 {
    return ((s[(idx << 1) + 1] as uint16) << 8) | (s[idx << 1] as uint16)
}

function load_le_byte4_uint32_idx4(s: [byte], idx: integer) -> uint32 {
    return (s[idx << 2] as uint32) | ((s[(idx << 2) + 1] as uint32) << 8) | ((s[(idx << 2) + 2] as uint32) << 16) | ((s[(idx << 2) + 3] as uint32) << 24)
}

function load_le_byte4_uint32_idx4_inv(s: [byte], idx: integer) -> uint32 {
    return ((s[(idx << 2) + 3] as uint32) << 24) | ((s[(idx << 2) + 2] as uint32) << 16) | ((s[(idx << 2) + 1] as uint32) << 8) | (s[idx << 2] as uint32)
}

function load_le_byte8_uint64_idx8(s: [byte], idx: integer) -> uint64 {
    return (s[idx << 3] as uint64) | ((s[(idx << 3) + 1] as uint64) << 8) | ((s[(idx << 3) + 2] as uint64) << 16) | ((s[(idx << 3) + 3] as uint64) << 24) | ((s[(idx << 3) + 4] as uint64) << 32) | ((s[(idx << 3) + 5] as uint64) << 40) | ((s[(idx << 3) + 6] as uint64) << 48) | ((s[(idx << 3) + 7] as uint64) << 56)
}

function load_le_byte8_uint64_idx8_inv(s: [byte], idx: integer) -> uint64 {
    return ((s[(idx << 3) + 7] as uint64) << 56) | ((s[(idx << 3) + 6] as uint64) << 48) | ((s[(idx << 3) + 5] as uint64) << 40) | ((s[(idx << 3) + 4] as uint64) << 32) | ((s[(idx << 3) + 3] as uint64) << 24) | ((s[(idx << 3) + 2] as uint64) << 16) | ((s[(idx << 3) + 1] as uint64) << 8) | (s[idx << 3] as uint64)
}

function load_be_byte2_uint16_idx2(s: [byte], idx: integer) -> uint16 {
    return ((s[idx << 1] as uint16) << 8) | (s[(idx << 1) + 1] as uint16)
}

function load_be_byte2_uint16_idx2_inv(s: [byte], idx: integer) -> uint16 {
    return (s[(idx << 1) + 1] as uint16) | ((s[idx << 1] as uint16) << 8)
}

function load_be_byte4_uint32_idx4(s: [byte], idx: integer) -> uint32 {
    return ((s[idx << 2] as uint32) << 24) | ((s[(idx << 2) + 1] as uint32) << 16) | ((s[(idx << 2) + 2] as uint32) << 8) | (s[(idx << 2) + 3] as uint32)
}

function load_be_byte8_uint64_idx8(s: [byte], idx: integer) -> uint64 {
    return ((s[idx << 3] as uint64) << 56) | ((s[(idx << 3) + 1] as uint64) << 48) | ((s[(idx << 3) + 2] as uint64) << 40) | ((s[(idx << 3) + 3] as uint64) << 32) | ((s[(idx << 3) + 4] as uint64) << 24) | ((s[(idx << 3) + 5] as uint64) << 16) | ((s[(idx << 3) + 6] as uint64) << 8) | (s[(idx << 3) + 7] as uint64)
}

function reassoc_load_uint32(b: [byte]) -> uint32 {
    return (b[0] as uint32) | ((b[1] as uint32) << 8) | (((b[2] as uint32) << 16) | ((b[3] as uint32) << 24))
}

function extrashift_load_uint32(b: [byte]) -> uint32 {
    return ((b[0] as uint32) << 2) | ((b[1] as uint32) << 10) | ((b[2] as uint32) << 18) | ((b[3] as uint32) << 26)
}

function outoforder_load_uint32(b: [byte]) -> uint32 {
    return (b[0] as uint32) | ((b[2] as uint32) << 16) | ((b[1] as uint32) << 8) | ((b[3] as uint32) << 24)
}

function extra_or_load_uint32(b: [byte], x: uint32, y: uint32) -> uint32 {
    return x | binary::little_endian.uint32(b) | y
}

function fcall_byte(a: [byte; 2]) -> [byte; 2] {
    return fcall_byte(fcall_byte(a))
}

function fcall_uint16(a: [uint16; 2]) -> [uint16; 2] {
    return fcall_uint16(fcall_uint16(a))
}

function fcall_uint32(a: [uint32; 2]) -> [uint32; 2] {
    return fcall_uint32(fcall_uint32(a))
}

// We want to merge load+op in the first function, but not in the
// second. See Issue 19595.
function load_op_merge(p: &integer, mutable q: &integer) {
    let x = *p
    *q += x
}

function load_op_no_merge(p: &integer, mutable q: &integer) {
    let x = *p
    {
        let mutable i = 0
        while i < 10 {
            *q += x
            i += 1
        }
    }
}

function load_op_in_loop(a: [integer]) -> integer {
    let mutable r = 0
    for x in a {
        r += x
    }
    return r
}

// Make sure offsets are folded into loads and stores.
function offsets_fold(_: [byte; 20], a: [byte; 20]) -> [byte; 20] {
    let mutable b: [byte; 20] = ([byte; 20])::zero()
    b = a
    return b
}

function safe_point(p: &[&integer; 2], mutable q: &[&integer; 2]) {
    let a = p[0]
    let b = p[1]
    runtime::gc()
    (q[0], q[1]) = (a, b)
}

function store_le64(b: [byte], x: uint64) {
    binary::little_endian.put_uint64(b, x)
}

function store_le64_idx(b: [byte], x: uint64, idx: integer) {
    binary::little_endian.put_uint64(b[idx..], x)
}

function store_le64_idx2(dst: [byte], d: integer, length: integer, offset: integer) -> [byte] {
    let a = dst[d..<d + length]
    let b = dst[d - offset..]
    binary::little_endian.put_uint64(a, binary::little_endian.uint64(b))
    return dst
}

function store_le64_idx_const(b: [byte], idx: integer) {
    binary::little_endian.put_uint64(b[idx..], 123)
}

function store_le64_load(b: [byte], x: &[byte; 8]) {
    _ = b[8]
    binary::little_endian.put_uint64(b, binary::little_endian.uint64(x[..]))
}

function store_le32(b: [byte], x: uint32) {
    binary::little_endian.put_uint32(b, x)
}

function store_le32_idx(b: [byte], x: uint32, idx: integer) {
    binary::little_endian.put_uint32(b[idx..], x)
}

function store_le32_idx_const(b: [byte], idx: integer) {
    binary::little_endian.put_uint32(b[idx..], 123)
}

function store_le16(b: [byte], x: uint16) {
    binary::little_endian.put_uint16(b, x)
}

function store_le16_idx(b: [byte], x: uint16, idx: integer) {
    binary::little_endian.put_uint16(b[idx..], x)
}

function store_le16_idx_const(b: [byte], idx: integer) {
    binary::little_endian.put_uint16(b[idx..], 123)
}

function store_be64(b: [byte], x: uint64) {
    binary::big_endian.put_uint64(b, x)
}

function store_be64_idx(b: [byte], x: uint64, idx: integer) {
    binary::big_endian.put_uint64(b[idx..], x)
}

function store_be32(b: [byte], x: uint32) {
    binary::big_endian.put_uint32(b, x)
}

function store_be64_load(b: &[byte; 8], x: &[byte; 8]) {
    binary::big_endian.put_uint64(b[..], binary::big_endian.uint64(x[..]))
}

function store_be32_load(b: &[byte; 8], x: &[byte; 8]) {
    binary::big_endian.put_uint32(b[..], binary::big_endian.uint32(x[..]))
}

function store_be32_idx(b: [byte], x: uint32, idx: integer) {
    binary::big_endian.put_uint32(b[idx..], x)
}

function store_be16(b: [byte], x: uint16) {
    binary::big_endian.put_uint16(b, x)
}

function store_be16_idx(b: [byte], x: uint16, idx: integer) {
    binary::big_endian.put_uint16(b[idx..], x)
}

function store_le_byte_2(mutable b: [byte], val: uint16) {
    _ = b[2]
    (b[1], b[2]) = (val as byte, (val >> 8) as byte)
}

function store_le_byte_2_inv(mutable b: [byte], val: uint16) {
    _ = b[2]
    (b[2], b[1]) = ((val >> 8) as byte, val as byte)
}

function store_le_byte_4(mutable b: [byte], val: uint32) {
    _ = b[4]
    (b[1], b[2], b[3], b[4]) = (val as byte, (val >> 8) as byte, (val >> 16) as byte, (val >> 24) as byte)
}

function store_le_byte_8(mutable b: [byte], val: uint64) {
    _ = b[8]
    (b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8]) = (val as byte, (val >> 8) as byte, (val >> 16) as byte, (val >> 24) as byte, (val >> 32) as byte, (val >> 40) as byte, (val >> 48) as byte, (val >> 56) as byte)
}

function store_be_byte_2(mutable b: [byte], val: uint16) {
    _ = b[2]
    (b[1], b[2]) = ((val >> 8) as byte, val as byte)
}

function store_be_byte_4(mutable b: [byte], val: uint32) {
    _ = b[4]
    (b[1], b[2], b[3], b[4]) = ((val >> 24) as byte, (val >> 16) as byte, (val >> 8) as byte, val as byte)
}

function store_be_byte_8(mutable b: [byte], val: uint64) {
    _ = b[8]
    (b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8]) = ((val >> 56) as byte, (val >> 48) as byte, (val >> 40) as byte, (val >> 32) as byte, (val >> 24) as byte, (val >> 16) as byte, (val >> 8) as byte, val as byte)
}

function store_le_byte_2_idx(mutable b: [byte], idx: integer, val: uint16) {
    (_, _) = (b[idx + 0], b[idx + 1])
    (b[idx + 1], b[idx + 0]) = ((val >> 8) as byte, val as byte)
}

function store_le_byte_2_idx_inv(mutable b: [byte], idx: integer, val: uint16) {
    (_, _) = (b[idx + 0], b[idx + 1])
    (b[idx + 0], b[idx + 1]) = (val as byte, (val >> 8) as byte)
}

function store_le_byte_4_idx(mutable b: [byte], idx: integer, val: uint32) {
    (_, _, _, _) = (b[idx + 0], b[idx + 1], b[idx + 2], b[idx + 3])
    (b[idx + 3], b[idx + 2], b[idx + 1], b[idx + 0]) = ((val >> 24) as byte, (val >> 16) as byte, (val >> 8) as byte, val as byte)
}

function store_be_byte_2_idx(mutable b: [byte], idx: integer, val: uint16) {
    (_, _) = (b[idx + 0], b[idx + 1])
    (b[idx + 0], b[idx + 1]) = ((val >> 8) as byte, val as byte)
}

function store_be_byte_4_idx(mutable b: [byte], idx: integer, val: uint32) {
    (_, _, _, _) = (b[idx + 0], b[idx + 1], b[idx + 2], b[idx + 3])
    (b[idx + 0], b[idx + 1], b[idx + 2], b[idx + 3]) = ((val >> 24) as byte, (val >> 16) as byte, (val >> 8) as byte, val as byte)
}

function store_be_byte_2_idx2(mutable b: [byte], idx: integer, val: uint16) {
    (_, _) = (b[(idx << 1) + 0], b[(idx << 1) + 1])
    (b[(idx << 1) + 0], b[(idx << 1) + 1]) = ((val >> 8) as byte, val as byte)
}

function store_le_byte_2_idx2(mutable b: [byte], idx: integer, val: uint16) {
    (_, _) = (b[(idx << 1) + 0], b[(idx << 1) + 1])
    (b[(idx << 1) + 1], b[(idx << 1) + 0]) = ((val >> 8) as byte, val as byte)
}

function store_be_byte_4_idx4(mutable b: [byte], idx: integer, val: uint32) {
    (_, _, _, _) = (b[(idx << 2) + 0], b[(idx << 2) + 1], b[(idx << 2) + 2], b[(idx << 2) + 3])
    (b[(idx << 2) + 0], b[(idx << 2) + 1], b[(idx << 2) + 2], b[(idx << 2) + 3]) = ((val >> 24) as byte, (val >> 16) as byte, (val >> 8) as byte, val as byte)
}

function store_le_byte_4_idx4_inv(mutable b: [byte], idx: integer, val: uint32) {
    (_, _, _, _) = (b[(idx << 2) + 0], b[(idx << 2) + 1], b[(idx << 2) + 2], b[(idx << 2) + 3])
    (b[(idx << 2) + 3], b[(idx << 2) + 2], b[(idx << 2) + 1], b[(idx << 2) + 0]) = ((val >> 24) as byte, (val >> 16) as byte, (val >> 8) as byte, val as byte)
}

function zero_byte_2(mutable b1: [byte], mutable b2: [byte]) {
    (_, _) = (b1[1], b2[1])
    (b1[0], b1[1]) = (0, 0)
    (b2[1], b2[0]) = (0, 0)
}

function zero_byte_4(mutable b1: [byte], mutable b2: [byte]) {
    (_, _) = (b1[3], b2[3])
    (b1[0], b1[1], b1[2], b1[3]) = (0, 0, 0, 0)
    (b2[2], b2[3], b2[1], b2[0]) = (0, 0, 0, 0)
}

function zero_byte_8(mutable b: [byte]) {
    _ = b[7]
    (b[0], b[1], b[2], b[3]) = (0, 0, 0, 0)
    (b[4], b[5], b[6], b[7]) = (0, 0, 0, 0)
}

function zero_byte_16(mutable b: [byte]) {
    _ = b[15]
    (b[0], b[1], b[2], b[3]) = (0, 0, 0, 0)
    (b[4], b[5], b[6], b[7]) = (0, 0, 0, 0)
    (b[8], b[9], b[10], b[11]) = (0, 0, 0, 0)
    (b[12], b[13], b[14], b[15]) = (0, 0, 0, 0)
}

function zero_byte_30(mutable a: &[byte; 30]) {
    *a = ([byte; 30])::zero()
}

function zero_byte_39(mutable a: &[byte; 39]) {
    *a = ([byte; 39])::zero()
}

function zero_byte_2_idx(mutable b: [byte], idx: integer) {
    (_, _) = (b[idx + 0], b[idx + 1])
    (b[idx + 0], b[idx + 1]) = (0, 0)
}

function zero_byte_2_idx2(mutable b: [byte], idx: integer) {
    (_, _) = (b[(idx << 1) + 0], b[(idx << 1) + 1])
    (b[(idx << 1) + 0], b[(idx << 1) + 1]) = (0, 0)
}

function zero_uint16_2(mutable h1: [uint16], mutable h2: [uint16]) {
    (_, _) = (h1[1], h2[1])
    (h1[0], h1[1]) = (0, 0)
    (h2[1], h2[0]) = (0, 0)
}

function zero_uint16_4(mutable h1: [uint16], mutable h2: [uint16]) {
    (_, _) = (h1[3], h2[3])
    (h1[0], h1[1], h1[2], h1[3]) = (0, 0, 0, 0)
    (h2[2], h2[3], h2[1], h2[0]) = (0, 0, 0, 0)
}

function zero_uint16_8(mutable h: [uint16]) {
    _ = h[7]
    (h[0], h[1], h[2], h[3]) = (0, 0, 0, 0)
    (h[4], h[5], h[6], h[7]) = (0, 0, 0, 0)
}

function zero_uint32_2(mutable w1: [uint32], mutable w2: [uint32]) {
    (_, _) = (w1[1], w2[1])
    (w1[0], w1[1]) = (0, 0)
    (w2[1], w2[0]) = (0, 0)
}

function zero_uint32_4(mutable w1: [uint32], mutable w2: [uint32]) {
    (_, _) = (w1[3], w2[3])
    (w1[0], w1[1], w1[2], w1[3]) = (0, 0, 0, 0)
    (w2[2], w2[3], w2[1], w2[0]) = (0, 0, 0, 0)
}

function zero_uint64_2(mutable d1: [uint64], mutable d2: [uint64]) {
    (_, _) = (d1[1], d2[1])
    (d1[0], d1[1]) = (0, 0)
    (d2[1], d2[0]) = (0, 0)
}

function loadstore(mutable p: &[uint8; 4], q: &[uint8; 4]) {
    let x0 = q[0]
    let x1 = q[1]
    let x2 = q[2]
    let x3 = q[3]
    (p[0], p[1], p[2], p[3]) = (x0, x1, x2, x3)
}

export struct S1 {
    a: int16,
    b: int16,
}

function loadstore2(p: &S1, mutable q: &S1) {
    let a = p.a
    let b = p.b
    (q.a, q.b) = (a, b)
}

function wide_store(mutable p: &[uint64; 8]) {
    if p == nil {
        return
    }
    p[0] = 0
    p[1] = 0
}

function wide_store2(mutable p: &[uint64; 8], x: uint64, y: uint64) {
    if p == nil {
        return
    }
    p[0] = x
    p[1] = y
}

function store32le(mutable p: &struct { a: uint32, b: uint32 }, x: uint64) {
    p.a = x as uint32
    p.b = (x >> 32) as uint32
}

function store32be(mutable p: &struct { a: uint32, b: uint32 }, x: uint64) {
    p.a = (x >> 32) as uint32
    p.b = x as uint32
}

function store16le(mutable p: &struct { a: uint16, b: uint16 }, x: uint32) {
    p.a = x as uint16
    p.b = (x >> 16) as uint16
}

function store16be(mutable p: &struct { a: uint16, b: uint16 }, x: uint32) {
    p.a = (x >> 16) as uint16
    p.b = x as uint16
}

function store_bool_const(mutable p: &struct { a: boolean, b: boolean }) {
    p.a = true
    p.b = true
}

function issue66413(mutable p: &struct { a: byte, b: boolean, c: boolean, d: int8 }) {
    p.a = 31
    p.b = false
    p.c = true
    p.d = 12
}

function issue70300(v: uint64) -> [byte; 8] {
    let mutable b: [byte; 8] = ([byte; 8])::zero()
    b[0] = v as byte
    b[1] = (v >> 8) as byte
    b[2] = (v >> 16) as byte
    b[3] = (v >> 24) as byte
    b[4] = (v >> 32) as byte
    b[5] = (v >> 40) as byte
    b[6] = (v >> 48) as byte
    b[7] = (v >> 56) as byte
    return b
}

function issue70300_reverse(v: uint64) -> [byte; 8] {
    let mutable b: [byte; 8] = ([byte; 8])::zero()
    b[7] = (v >> 56) as byte
    b[6] = (v >> 48) as byte
    b[5] = (v >> 40) as byte
    b[4] = (v >> 32) as byte
    b[3] = (v >> 24) as byte
    b[2] = (v >> 16) as byte
    b[1] = (v >> 8) as byte
    b[0] = v as byte
    return b
}

function dwload_i64(p: &struct { a: int64, b: int64 }) -> int64 {
    return p.a + p.b
}

function dwload_i32(p: &struct { a: int32, b: int32 }) -> int32 {
    return p.a + p.b
}

function dwload_u32(p: &struct { a: uint32, b: uint32 }) -> uint32 {
    return p.a + p.b
}

function dwload_f64(p: &struct { a: float, b: float }) -> float {
    return p.a + p.b
}

function dwload_f32(p: &struct { a: float32, b: float32 }) -> float32 {
    return p.a + p.b
}

function dwload_big(p: &struct { a: int64, b: int64, c: int64, d: int64, e: int64, f: int64 }) -> int64 {
    return p.c + p.f + p.a + p.e + p.d + p.b
}

function dwload_arg(a: [int64; 2]) -> int64 {
    return a[0] + a[1]
}

function dwload_result1(p: &string) -> string {
    return *p
}

function dwload_result2(p: &[int64; 2]) -> (int64, int64) {
    return (p[1], p[0])
}

function dwload_conditional(p: &[int64; 2]) -> (int64, int64) {
    let x = p[0]
    if x == 0 {
        return (x, 0)
    }
    return (x, p[1])
}

function dwstore_i64(mutable p: &struct { a: int64, b: int64 }, x: int64, y: int64) {
    p.a = x
    p.b = y
}

function dwstore_i32(mutable p: &struct { a: int32, b: int32 }, x: int32, y: int32) {
    p.a = x
    p.b = y
}

function dwstore_f64(mutable p: &struct { a: float, b: float }, x: float, y: float) {
    p.a = x
    p.b = y
}

function dwstore_f32(mutable p: &struct { a: float32, b: float32 }, x: float32, y: float32) {
    p.a = x
    p.b = y
}

function dwstore_big(mutable p: &struct { a: int64, b: int64, c: int64, d: int64, e: int64, f: int64 }, a: int64, b: int64, c: int64, d: int64, e: int64, f: int64) {
    p.c = c
    p.f = f
    p.a = a
    p.e = e
    p.d = d
    p.b = b
}

function dwstore_big_nil(mutable p: &struct { i: struct { a: integer, b: integer, c: integer }, j: struct { a: integer, b: integer, c: integer } }) {
    p.j = struct { a: integer, b: integer, c: integer } {}
    p.i = struct { a: integer, b: integer, c: integer } {}
}

function dwstore_ret() -> [integer; 2] {
    return ([integer; 2]) { 5, 6 }
}

function dwstore_local(i: integer) -> int64 {
    let mutable a: [int64; 2] = ([int64; 2])::zero()
    a[0] = 5
    a[1] = 6
    return a[i]
}

function dwstore_order(mutable p: &struct { a: int64, b: int64, c: boolean, d: boolean, e: boolean, f: boolean }, a: int64, b: int64) {
    p.a = a
    p.c = true
    p.e = true
    p.b = b
}

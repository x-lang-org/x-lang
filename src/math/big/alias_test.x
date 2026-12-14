// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/alias_test.go
module big_test

import crypto.rand as cryptorand
import math.big
import math.rand
import reflect
import testing
import testing.quick
import fmt
import unsafe as _

function equal(mutable z: &big::Int, x: &big::Int) -> boolean {
    return z.cmp(x) == 0
}

struct BigInt {
    export int: &big::Int,
}

export function (self_recv: BigInt).abs(x: &big::Int) -> &big::Int {
    return self_recv.int.abs(x)
}

export function (self_recv: BigInt).add(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.add(x, y)
}

export function (self_recv: BigInt).and(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.and(x, y)
}

export function (self_recv: BigInt).and_not(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.and_not(x, y)
}

export function (self_recv: BigInt).append(buf: [byte], base: integer) -> [byte] {
    return self_recv.int.append(buf, base)
}

export function (self_recv: BigInt).append_text(b: [byte]) -> ([byte], Error) {
    return self_recv.int.append_text(b)
}

export function (self_recv: BigInt).binomial(n: int64, k: int64) -> &big::Int {
    return self_recv.int.binomial(n, k)
}

export function (self_recv: BigInt).bit(i: integer) -> uint {
    return self_recv.int.bit(i)
}

export function (self_recv: BigInt).bit_len() -> integer {
    return self_recv.int.bit_len()
}

export function (self_recv: BigInt).bits() -> [big::Word] {
    return self_recv.int.bits()
}

export function (self_recv: BigInt).bytes() -> [byte] {
    return self_recv.int.bytes()
}

export function (self_recv: BigInt).cmp(y: &big::Int) -> integer {
    return self_recv.int.cmp(y)
}

export function (self_recv: BigInt).cmp_abs(y: &big::Int) -> integer {
    return self_recv.int.cmp_abs(y)
}

export function (self_recv: BigInt).div(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.div(x, y)
}

export function (self_recv: BigInt).div_mod(x: &big::Int, y: &big::Int, m: &big::Int) -> (&big::Int, &big::Int) {
    return self_recv.int.div_mod(x, y, m)
}

export function (self_recv: BigInt).divide(x: &big::Int, y: &big::Int, r: &big::Int, mode: big::RoundingMode) -> (&big::Int, &big::Int) {
    return self_recv.int.divide(x, y, r, mode)
}

export function (self_recv: BigInt).exp(x: &big::Int, y: &big::Int, m: &big::Int) -> &big::Int {
    return self_recv.int.exp(x, y, m)
}

export function (self_recv: BigInt).fill_bytes(buf: [byte]) -> [byte] {
    return self_recv.int.fill_bytes(buf)
}

export function (self_recv: BigInt).float64() -> (float, big::Accuracy) {
    return self_recv.int.float64()
}

export function (self_recv: BigInt).format(s: fmt::State, ch: int32) {
    self_recv.int.format(s, ch)
}

export function (self_recv: BigInt).gcd(x: &big::Int, y: &big::Int, a: &big::Int, b: &big::Int) -> &big::Int {
    return self_recv.int.gcd(x, y, a, b)
}

export function (self_recv: BigInt).gob_decode(buf: [byte]) -> Error {
    return self_recv.int.gob_decode(buf)
}

export function (self_recv: BigInt).gob_encode() -> ([byte], Error) {
    return self_recv.int.gob_encode()
}

export function (self_recv: BigInt).int64() -> int64 {
    return self_recv.int.int64()
}

export function (self_recv: BigInt).is_int64() -> boolean {
    return self_recv.int.is_int64()
}

export function (self_recv: BigInt).is_uint64() -> boolean {
    return self_recv.int.is_uint64()
}

export function (self_recv: BigInt).lsh(x: &big::Int, n: uint) -> &big::Int {
    return self_recv.int.lsh(x, n)
}

export function (self_recv: BigInt).marshal_json() -> ([byte], Error) {
    return self_recv.int.marshal_json()
}

export function (self_recv: BigInt).marshal_text() -> ([byte], Error) {
    return self_recv.int.marshal_text()
}

export function (self_recv: BigInt).mod(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.mod(x, y)
}

export function (self_recv: BigInt).mod_inverse(g: &big::Int, n: &big::Int) -> &big::Int {
    return self_recv.int.mod_inverse(g, n)
}

export function (self_recv: BigInt).mod_sqrt(x: &big::Int, p: &big::Int) -> &big::Int {
    return self_recv.int.mod_sqrt(x, p)
}

export function (self_recv: BigInt).mul(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.mul(x, y)
}

export function (self_recv: BigInt).mul_range(a: int64, b: int64) -> &big::Int {
    return self_recv.int.mul_range(a, b)
}

export function (self_recv: BigInt).neg(x: &big::Int) -> &big::Int {
    return self_recv.int.neg(x)
}

export function (self_recv: BigInt).not(x: &big::Int) -> &big::Int {
    return self_recv.int.not(x)
}

export function (self_recv: BigInt).or(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.or(x, y)
}

export function (self_recv: BigInt).probably_prime(n: integer) -> boolean {
    return self_recv.int.probably_prime(n)
}

export function (self_recv: BigInt).quo(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.quo(x, y)
}

export function (self_recv: BigInt).quo_rem(x: &big::Int, y: &big::Int, r: &big::Int) -> (&big::Int, &big::Int) {
    return self_recv.int.quo_rem(x, y, r)
}

export function (self_recv: BigInt).rand(rnd: &rand::Rand, n: &big::Int) -> &big::Int {
    return self_recv.int.rand(rnd, n)
}

export function (self_recv: BigInt).rem(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.rem(x, y)
}

export function (self_recv: BigInt).rsh(x: &big::Int, n: uint) -> &big::Int {
    return self_recv.int.rsh(x, n)
}

export function (self_recv: BigInt).scan(s: fmt::ScanState, ch: int32) -> Error {
    return self_recv.int.scan(s, ch)
}

export function (self_recv: BigInt).set(x: &big::Int) -> &big::Int {
    return self_recv.int.set(x)
}

export function (self_recv: BigInt).set_bit(x: &big::Int, i: integer, b: uint) -> &big::Int {
    return self_recv.int.set_bit(x, i, b)
}

export function (self_recv: BigInt).set_bits(abs: [big::Word]) -> &big::Int {
    return self_recv.int.set_bits(abs)
}

export function (self_recv: BigInt).set_bytes(buf: [byte]) -> &big::Int {
    return self_recv.int.set_bytes(buf)
}

export function (self_recv: BigInt).set_int64(x: int64) -> &big::Int {
    return self_recv.int.set_int64(x)
}

export function (self_recv: BigInt).set_string(s: string, base: integer) -> (&big::Int, boolean) {
    return self_recv.int.set_string(s, base)
}

export function (self_recv: BigInt).set_uint64(x: uint64) -> &big::Int {
    return self_recv.int.set_uint64(x)
}

export function (self_recv: BigInt).sign() -> integer {
    return self_recv.int.sign()
}

export function (self_recv: BigInt).sqrt(x: &big::Int) -> &big::Int {
    return self_recv.int.sqrt(x)
}

export function (self_recv: BigInt).string() -> string {
    return self_recv.int.string()
}

export function (self_recv: BigInt).sub(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.sub(x, y)
}

export function (self_recv: BigInt).text(base: integer) -> string {
    return self_recv.int.text(base)
}

export function (self_recv: BigInt).trailing_zero_bits() -> uint {
    return self_recv.int.trailing_zero_bits()
}

export function (self_recv: BigInt).uint64() -> uint64 {
    return self_recv.int.uint64()
}

export function (self_recv: BigInt).unmarshal_json(text: [byte]) -> Error {
    return self_recv.int.unmarshal_json(text)
}

export function (self_recv: BigInt).unmarshal_text(text: [byte]) -> Error {
    return self_recv.int.unmarshal_text(text)
}

export function (self_recv: BigInt).xor(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.xor(x, y)
}

//go:linkname generate_positive_int math/big.generatePositiveInt
function generate_positive_int(mutable rand: &rand::Rand, size: integer) -> &big::Int {
    let mutable n = big::new_int(1)
    n.lsh(n, rand.intn(size * 8) as uint)
    n.rand(rand, n)
    return n
}

export function (BigInt).generate(mutable rand: &rand::Rand, size: integer) -> reflect::Value {
    let mutable n = generate_positive_int(rand, size)
    if rand.intn(4) == 0 {
        n.neg(n)
    }
    return reflect::value_of(BigInt { int: n })
}

struct NotZeroInt {
    export int: &big::Int,
}

export function (self_recv: NotZeroInt).abs(x: &big::Int) -> &big::Int {
    return self_recv.int.abs(x)
}

export function (self_recv: NotZeroInt).add(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.add(x, y)
}

export function (self_recv: NotZeroInt).and(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.and(x, y)
}

export function (self_recv: NotZeroInt).and_not(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.and_not(x, y)
}

export function (self_recv: NotZeroInt).append(buf: [byte], base: integer) -> [byte] {
    return self_recv.int.append(buf, base)
}

export function (self_recv: NotZeroInt).append_text(b: [byte]) -> ([byte], Error) {
    return self_recv.int.append_text(b)
}

export function (self_recv: NotZeroInt).binomial(n: int64, k: int64) -> &big::Int {
    return self_recv.int.binomial(n, k)
}

export function (self_recv: NotZeroInt).bit(i: integer) -> uint {
    return self_recv.int.bit(i)
}

export function (self_recv: NotZeroInt).bit_len() -> integer {
    return self_recv.int.bit_len()
}

export function (self_recv: NotZeroInt).bits() -> [big::Word] {
    return self_recv.int.bits()
}

export function (self_recv: NotZeroInt).bytes() -> [byte] {
    return self_recv.int.bytes()
}

export function (self_recv: NotZeroInt).cmp(y: &big::Int) -> integer {
    return self_recv.int.cmp(y)
}

export function (self_recv: NotZeroInt).cmp_abs(y: &big::Int) -> integer {
    return self_recv.int.cmp_abs(y)
}

export function (self_recv: NotZeroInt).div(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.div(x, y)
}

export function (self_recv: NotZeroInt).div_mod(x: &big::Int, y: &big::Int, m: &big::Int) -> (&big::Int, &big::Int) {
    return self_recv.int.div_mod(x, y, m)
}

export function (self_recv: NotZeroInt).divide(x: &big::Int, y: &big::Int, r: &big::Int, mode: big::RoundingMode) -> (&big::Int, &big::Int) {
    return self_recv.int.divide(x, y, r, mode)
}

export function (self_recv: NotZeroInt).exp(x: &big::Int, y: &big::Int, m: &big::Int) -> &big::Int {
    return self_recv.int.exp(x, y, m)
}

export function (self_recv: NotZeroInt).fill_bytes(buf: [byte]) -> [byte] {
    return self_recv.int.fill_bytes(buf)
}

export function (self_recv: NotZeroInt).float64() -> (float, big::Accuracy) {
    return self_recv.int.float64()
}

export function (self_recv: NotZeroInt).format(s: fmt::State, ch: int32) {
    self_recv.int.format(s, ch)
}

export function (self_recv: NotZeroInt).gcd(x: &big::Int, y: &big::Int, a: &big::Int, b: &big::Int) -> &big::Int {
    return self_recv.int.gcd(x, y, a, b)
}

export function (self_recv: NotZeroInt).gob_decode(buf: [byte]) -> Error {
    return self_recv.int.gob_decode(buf)
}

export function (self_recv: NotZeroInt).gob_encode() -> ([byte], Error) {
    return self_recv.int.gob_encode()
}

export function (self_recv: NotZeroInt).int64() -> int64 {
    return self_recv.int.int64()
}

export function (self_recv: NotZeroInt).is_int64() -> boolean {
    return self_recv.int.is_int64()
}

export function (self_recv: NotZeroInt).is_uint64() -> boolean {
    return self_recv.int.is_uint64()
}

export function (self_recv: NotZeroInt).lsh(x: &big::Int, n: uint) -> &big::Int {
    return self_recv.int.lsh(x, n)
}

export function (self_recv: NotZeroInt).marshal_json() -> ([byte], Error) {
    return self_recv.int.marshal_json()
}

export function (self_recv: NotZeroInt).marshal_text() -> ([byte], Error) {
    return self_recv.int.marshal_text()
}

export function (self_recv: NotZeroInt).mod(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.mod(x, y)
}

export function (self_recv: NotZeroInt).mod_inverse(g: &big::Int, n: &big::Int) -> &big::Int {
    return self_recv.int.mod_inverse(g, n)
}

export function (self_recv: NotZeroInt).mod_sqrt(x: &big::Int, p: &big::Int) -> &big::Int {
    return self_recv.int.mod_sqrt(x, p)
}

export function (self_recv: NotZeroInt).mul(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.mul(x, y)
}

export function (self_recv: NotZeroInt).mul_range(a: int64, b: int64) -> &big::Int {
    return self_recv.int.mul_range(a, b)
}

export function (self_recv: NotZeroInt).neg(x: &big::Int) -> &big::Int {
    return self_recv.int.neg(x)
}

export function (self_recv: NotZeroInt).not(x: &big::Int) -> &big::Int {
    return self_recv.int.not(x)
}

export function (self_recv: NotZeroInt).or(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.or(x, y)
}

export function (self_recv: NotZeroInt).probably_prime(n: integer) -> boolean {
    return self_recv.int.probably_prime(n)
}

export function (self_recv: NotZeroInt).quo(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.quo(x, y)
}

export function (self_recv: NotZeroInt).quo_rem(x: &big::Int, y: &big::Int, r: &big::Int) -> (&big::Int, &big::Int) {
    return self_recv.int.quo_rem(x, y, r)
}

export function (self_recv: NotZeroInt).rand(rnd: &rand::Rand, n: &big::Int) -> &big::Int {
    return self_recv.int.rand(rnd, n)
}

export function (self_recv: NotZeroInt).rem(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.rem(x, y)
}

export function (self_recv: NotZeroInt).rsh(x: &big::Int, n: uint) -> &big::Int {
    return self_recv.int.rsh(x, n)
}

export function (self_recv: NotZeroInt).scan(s: fmt::ScanState, ch: int32) -> Error {
    return self_recv.int.scan(s, ch)
}

export function (self_recv: NotZeroInt).set(x: &big::Int) -> &big::Int {
    return self_recv.int.set(x)
}

export function (self_recv: NotZeroInt).set_bit(x: &big::Int, i: integer, b: uint) -> &big::Int {
    return self_recv.int.set_bit(x, i, b)
}

export function (self_recv: NotZeroInt).set_bits(abs: [big::Word]) -> &big::Int {
    return self_recv.int.set_bits(abs)
}

export function (self_recv: NotZeroInt).set_bytes(buf: [byte]) -> &big::Int {
    return self_recv.int.set_bytes(buf)
}

export function (self_recv: NotZeroInt).set_int64(x: int64) -> &big::Int {
    return self_recv.int.set_int64(x)
}

export function (self_recv: NotZeroInt).set_string(s: string, base: integer) -> (&big::Int, boolean) {
    return self_recv.int.set_string(s, base)
}

export function (self_recv: NotZeroInt).set_uint64(x: uint64) -> &big::Int {
    return self_recv.int.set_uint64(x)
}

export function (self_recv: NotZeroInt).sign() -> integer {
    return self_recv.int.sign()
}

export function (self_recv: NotZeroInt).sqrt(x: &big::Int) -> &big::Int {
    return self_recv.int.sqrt(x)
}

export function (self_recv: NotZeroInt).string() -> string {
    return self_recv.int.string()
}

export function (self_recv: NotZeroInt).sub(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.sub(x, y)
}

export function (self_recv: NotZeroInt).text(base: integer) -> string {
    return self_recv.int.text(base)
}

export function (self_recv: NotZeroInt).trailing_zero_bits() -> uint {
    return self_recv.int.trailing_zero_bits()
}

export function (self_recv: NotZeroInt).uint64() -> uint64 {
    return self_recv.int.uint64()
}

export function (self_recv: NotZeroInt).unmarshal_json(text: [byte]) -> Error {
    return self_recv.int.unmarshal_json(text)
}

export function (self_recv: NotZeroInt).unmarshal_text(text: [byte]) -> Error {
    return self_recv.int.unmarshal_text(text)
}

export function (self_recv: NotZeroInt).xor(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.xor(x, y)
}

export function (NotZeroInt).generate(mutable rand: &rand::Rand, size: integer) -> reflect::Value {
    let mutable n = generate_positive_int(rand, size)
    if rand.intn(4) == 0 {
        n.neg(n)
    }
    if n.sign() == 0 {
        n.set_int64(1)
    }
    return reflect::value_of(NotZeroInt { int: n })
}

struct PositiveInt {
    export int: &big::Int,
}

export function (self_recv: PositiveInt).abs(x: &big::Int) -> &big::Int {
    return self_recv.int.abs(x)
}

export function (self_recv: PositiveInt).add(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.add(x, y)
}

export function (self_recv: PositiveInt).and(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.and(x, y)
}

export function (self_recv: PositiveInt).and_not(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.and_not(x, y)
}

export function (self_recv: PositiveInt).append(buf: [byte], base: integer) -> [byte] {
    return self_recv.int.append(buf, base)
}

export function (self_recv: PositiveInt).append_text(b: [byte]) -> ([byte], Error) {
    return self_recv.int.append_text(b)
}

export function (self_recv: PositiveInt).binomial(n: int64, k: int64) -> &big::Int {
    return self_recv.int.binomial(n, k)
}

export function (self_recv: PositiveInt).bit(i: integer) -> uint {
    return self_recv.int.bit(i)
}

export function (self_recv: PositiveInt).bit_len() -> integer {
    return self_recv.int.bit_len()
}

export function (self_recv: PositiveInt).bits() -> [big::Word] {
    return self_recv.int.bits()
}

export function (self_recv: PositiveInt).bytes() -> [byte] {
    return self_recv.int.bytes()
}

export function (self_recv: PositiveInt).cmp(y: &big::Int) -> integer {
    return self_recv.int.cmp(y)
}

export function (self_recv: PositiveInt).cmp_abs(y: &big::Int) -> integer {
    return self_recv.int.cmp_abs(y)
}

export function (self_recv: PositiveInt).div(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.div(x, y)
}

export function (self_recv: PositiveInt).div_mod(x: &big::Int, y: &big::Int, m: &big::Int) -> (&big::Int, &big::Int) {
    return self_recv.int.div_mod(x, y, m)
}

export function (self_recv: PositiveInt).divide(x: &big::Int, y: &big::Int, r: &big::Int, mode: big::RoundingMode) -> (&big::Int, &big::Int) {
    return self_recv.int.divide(x, y, r, mode)
}

export function (self_recv: PositiveInt).exp(x: &big::Int, y: &big::Int, m: &big::Int) -> &big::Int {
    return self_recv.int.exp(x, y, m)
}

export function (self_recv: PositiveInt).fill_bytes(buf: [byte]) -> [byte] {
    return self_recv.int.fill_bytes(buf)
}

export function (self_recv: PositiveInt).float64() -> (float, big::Accuracy) {
    return self_recv.int.float64()
}

export function (self_recv: PositiveInt).format(s: fmt::State, ch: int32) {
    self_recv.int.format(s, ch)
}

export function (self_recv: PositiveInt).gcd(x: &big::Int, y: &big::Int, a: &big::Int, b: &big::Int) -> &big::Int {
    return self_recv.int.gcd(x, y, a, b)
}

export function (self_recv: PositiveInt).gob_decode(buf: [byte]) -> Error {
    return self_recv.int.gob_decode(buf)
}

export function (self_recv: PositiveInt).gob_encode() -> ([byte], Error) {
    return self_recv.int.gob_encode()
}

export function (self_recv: PositiveInt).int64() -> int64 {
    return self_recv.int.int64()
}

export function (self_recv: PositiveInt).is_int64() -> boolean {
    return self_recv.int.is_int64()
}

export function (self_recv: PositiveInt).is_uint64() -> boolean {
    return self_recv.int.is_uint64()
}

export function (self_recv: PositiveInt).lsh(x: &big::Int, n: uint) -> &big::Int {
    return self_recv.int.lsh(x, n)
}

export function (self_recv: PositiveInt).marshal_json() -> ([byte], Error) {
    return self_recv.int.marshal_json()
}

export function (self_recv: PositiveInt).marshal_text() -> ([byte], Error) {
    return self_recv.int.marshal_text()
}

export function (self_recv: PositiveInt).mod(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.mod(x, y)
}

export function (self_recv: PositiveInt).mod_inverse(g: &big::Int, n: &big::Int) -> &big::Int {
    return self_recv.int.mod_inverse(g, n)
}

export function (self_recv: PositiveInt).mod_sqrt(x: &big::Int, p: &big::Int) -> &big::Int {
    return self_recv.int.mod_sqrt(x, p)
}

export function (self_recv: PositiveInt).mul(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.mul(x, y)
}

export function (self_recv: PositiveInt).mul_range(a: int64, b: int64) -> &big::Int {
    return self_recv.int.mul_range(a, b)
}

export function (self_recv: PositiveInt).neg(x: &big::Int) -> &big::Int {
    return self_recv.int.neg(x)
}

export function (self_recv: PositiveInt).not(x: &big::Int) -> &big::Int {
    return self_recv.int.not(x)
}

export function (self_recv: PositiveInt).or(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.or(x, y)
}

export function (self_recv: PositiveInt).probably_prime(n: integer) -> boolean {
    return self_recv.int.probably_prime(n)
}

export function (self_recv: PositiveInt).quo(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.quo(x, y)
}

export function (self_recv: PositiveInt).quo_rem(x: &big::Int, y: &big::Int, r: &big::Int) -> (&big::Int, &big::Int) {
    return self_recv.int.quo_rem(x, y, r)
}

export function (self_recv: PositiveInt).rand(rnd: &rand::Rand, n: &big::Int) -> &big::Int {
    return self_recv.int.rand(rnd, n)
}

export function (self_recv: PositiveInt).rem(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.rem(x, y)
}

export function (self_recv: PositiveInt).rsh(x: &big::Int, n: uint) -> &big::Int {
    return self_recv.int.rsh(x, n)
}

export function (self_recv: PositiveInt).scan(s: fmt::ScanState, ch: int32) -> Error {
    return self_recv.int.scan(s, ch)
}

export function (self_recv: PositiveInt).set(x: &big::Int) -> &big::Int {
    return self_recv.int.set(x)
}

export function (self_recv: PositiveInt).set_bit(x: &big::Int, i: integer, b: uint) -> &big::Int {
    return self_recv.int.set_bit(x, i, b)
}

export function (self_recv: PositiveInt).set_bits(abs: [big::Word]) -> &big::Int {
    return self_recv.int.set_bits(abs)
}

export function (self_recv: PositiveInt).set_bytes(buf: [byte]) -> &big::Int {
    return self_recv.int.set_bytes(buf)
}

export function (self_recv: PositiveInt).set_int64(x: int64) -> &big::Int {
    return self_recv.int.set_int64(x)
}

export function (self_recv: PositiveInt).set_string(s: string, base: integer) -> (&big::Int, boolean) {
    return self_recv.int.set_string(s, base)
}

export function (self_recv: PositiveInt).set_uint64(x: uint64) -> &big::Int {
    return self_recv.int.set_uint64(x)
}

export function (self_recv: PositiveInt).sign() -> integer {
    return self_recv.int.sign()
}

export function (self_recv: PositiveInt).sqrt(x: &big::Int) -> &big::Int {
    return self_recv.int.sqrt(x)
}

export function (self_recv: PositiveInt).string() -> string {
    return self_recv.int.string()
}

export function (self_recv: PositiveInt).sub(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.sub(x, y)
}

export function (self_recv: PositiveInt).text(base: integer) -> string {
    return self_recv.int.text(base)
}

export function (self_recv: PositiveInt).trailing_zero_bits() -> uint {
    return self_recv.int.trailing_zero_bits()
}

export function (self_recv: PositiveInt).uint64() -> uint64 {
    return self_recv.int.uint64()
}

export function (self_recv: PositiveInt).unmarshal_json(text: [byte]) -> Error {
    return self_recv.int.unmarshal_json(text)
}

export function (self_recv: PositiveInt).unmarshal_text(text: [byte]) -> Error {
    return self_recv.int.unmarshal_text(text)
}

export function (self_recv: PositiveInt).xor(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.xor(x, y)
}

export function (PositiveInt).generate(rand: &rand::Rand, size: integer) -> reflect::Value {
    let n = generate_positive_int(rand, size)
    return reflect::value_of(PositiveInt { int: n })
}

struct Prime {
    export int: &big::Int,
}

export function (self_recv: Prime).abs(x: &big::Int) -> &big::Int {
    return self_recv.int.abs(x)
}

export function (self_recv: Prime).add(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.add(x, y)
}

export function (self_recv: Prime).and(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.and(x, y)
}

export function (self_recv: Prime).and_not(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.and_not(x, y)
}

export function (self_recv: Prime).append(buf: [byte], base: integer) -> [byte] {
    return self_recv.int.append(buf, base)
}

export function (self_recv: Prime).append_text(b: [byte]) -> ([byte], Error) {
    return self_recv.int.append_text(b)
}

export function (self_recv: Prime).binomial(n: int64, k: int64) -> &big::Int {
    return self_recv.int.binomial(n, k)
}

export function (self_recv: Prime).bit(i: integer) -> uint {
    return self_recv.int.bit(i)
}

export function (self_recv: Prime).bit_len() -> integer {
    return self_recv.int.bit_len()
}

export function (self_recv: Prime).bits() -> [big::Word] {
    return self_recv.int.bits()
}

export function (self_recv: Prime).bytes() -> [byte] {
    return self_recv.int.bytes()
}

export function (self_recv: Prime).cmp(y: &big::Int) -> integer {
    return self_recv.int.cmp(y)
}

export function (self_recv: Prime).cmp_abs(y: &big::Int) -> integer {
    return self_recv.int.cmp_abs(y)
}

export function (self_recv: Prime).div(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.div(x, y)
}

export function (self_recv: Prime).div_mod(x: &big::Int, y: &big::Int, m: &big::Int) -> (&big::Int, &big::Int) {
    return self_recv.int.div_mod(x, y, m)
}

export function (self_recv: Prime).divide(x: &big::Int, y: &big::Int, r: &big::Int, mode: big::RoundingMode) -> (&big::Int, &big::Int) {
    return self_recv.int.divide(x, y, r, mode)
}

export function (self_recv: Prime).exp(x: &big::Int, y: &big::Int, m: &big::Int) -> &big::Int {
    return self_recv.int.exp(x, y, m)
}

export function (self_recv: Prime).fill_bytes(buf: [byte]) -> [byte] {
    return self_recv.int.fill_bytes(buf)
}

export function (self_recv: Prime).float64() -> (float, big::Accuracy) {
    return self_recv.int.float64()
}

export function (self_recv: Prime).format(s: fmt::State, ch: int32) {
    self_recv.int.format(s, ch)
}

export function (self_recv: Prime).gcd(x: &big::Int, y: &big::Int, a: &big::Int, b: &big::Int) -> &big::Int {
    return self_recv.int.gcd(x, y, a, b)
}

export function (self_recv: Prime).gob_decode(buf: [byte]) -> Error {
    return self_recv.int.gob_decode(buf)
}

export function (self_recv: Prime).gob_encode() -> ([byte], Error) {
    return self_recv.int.gob_encode()
}

export function (self_recv: Prime).int64() -> int64 {
    return self_recv.int.int64()
}

export function (self_recv: Prime).is_int64() -> boolean {
    return self_recv.int.is_int64()
}

export function (self_recv: Prime).is_uint64() -> boolean {
    return self_recv.int.is_uint64()
}

export function (self_recv: Prime).lsh(x: &big::Int, n: uint) -> &big::Int {
    return self_recv.int.lsh(x, n)
}

export function (self_recv: Prime).marshal_json() -> ([byte], Error) {
    return self_recv.int.marshal_json()
}

export function (self_recv: Prime).marshal_text() -> ([byte], Error) {
    return self_recv.int.marshal_text()
}

export function (self_recv: Prime).mod(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.mod(x, y)
}

export function (self_recv: Prime).mod_inverse(g: &big::Int, n: &big::Int) -> &big::Int {
    return self_recv.int.mod_inverse(g, n)
}

export function (self_recv: Prime).mod_sqrt(x: &big::Int, p: &big::Int) -> &big::Int {
    return self_recv.int.mod_sqrt(x, p)
}

export function (self_recv: Prime).mul(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.mul(x, y)
}

export function (self_recv: Prime).mul_range(a: int64, b: int64) -> &big::Int {
    return self_recv.int.mul_range(a, b)
}

export function (self_recv: Prime).neg(x: &big::Int) -> &big::Int {
    return self_recv.int.neg(x)
}

export function (self_recv: Prime).not(x: &big::Int) -> &big::Int {
    return self_recv.int.not(x)
}

export function (self_recv: Prime).or(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.or(x, y)
}

export function (self_recv: Prime).probably_prime(n: integer) -> boolean {
    return self_recv.int.probably_prime(n)
}

export function (self_recv: Prime).quo(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.quo(x, y)
}

export function (self_recv: Prime).quo_rem(x: &big::Int, y: &big::Int, r: &big::Int) -> (&big::Int, &big::Int) {
    return self_recv.int.quo_rem(x, y, r)
}

export function (self_recv: Prime).rand(rnd: &rand::Rand, n: &big::Int) -> &big::Int {
    return self_recv.int.rand(rnd, n)
}

export function (self_recv: Prime).rem(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.rem(x, y)
}

export function (self_recv: Prime).rsh(x: &big::Int, n: uint) -> &big::Int {
    return self_recv.int.rsh(x, n)
}

export function (self_recv: Prime).scan(s: fmt::ScanState, ch: int32) -> Error {
    return self_recv.int.scan(s, ch)
}

export function (self_recv: Prime).set(x: &big::Int) -> &big::Int {
    return self_recv.int.set(x)
}

export function (self_recv: Prime).set_bit(x: &big::Int, i: integer, b: uint) -> &big::Int {
    return self_recv.int.set_bit(x, i, b)
}

export function (self_recv: Prime).set_bits(abs: [big::Word]) -> &big::Int {
    return self_recv.int.set_bits(abs)
}

export function (self_recv: Prime).set_bytes(buf: [byte]) -> &big::Int {
    return self_recv.int.set_bytes(buf)
}

export function (self_recv: Prime).set_int64(x: int64) -> &big::Int {
    return self_recv.int.set_int64(x)
}

export function (self_recv: Prime).set_string(s: string, base: integer) -> (&big::Int, boolean) {
    return self_recv.int.set_string(s, base)
}

export function (self_recv: Prime).set_uint64(x: uint64) -> &big::Int {
    return self_recv.int.set_uint64(x)
}

export function (self_recv: Prime).sign() -> integer {
    return self_recv.int.sign()
}

export function (self_recv: Prime).sqrt(x: &big::Int) -> &big::Int {
    return self_recv.int.sqrt(x)
}

export function (self_recv: Prime).string() -> string {
    return self_recv.int.string()
}

export function (self_recv: Prime).sub(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.sub(x, y)
}

export function (self_recv: Prime).text(base: integer) -> string {
    return self_recv.int.text(base)
}

export function (self_recv: Prime).trailing_zero_bits() -> uint {
    return self_recv.int.trailing_zero_bits()
}

export function (self_recv: Prime).uint64() -> uint64 {
    return self_recv.int.uint64()
}

export function (self_recv: Prime).unmarshal_json(text: [byte]) -> Error {
    return self_recv.int.unmarshal_json(text)
}

export function (self_recv: Prime).unmarshal_text(text: [byte]) -> Error {
    return self_recv.int.unmarshal_text(text)
}

export function (self_recv: Prime).xor(x: &big::Int, y: &big::Int) -> &big::Int {
    return self_recv.int.xor(x, y)
}

export function (Prime).generate(mutable r: &rand::Rand, size: integer) -> reflect::Value {
    let (n, err) = cryptorand::prime(r, r.intn(size * 8 - 2) + 2)
    if err != nil {
        panic(err)
    }
    return reflect::value_of(Prime { int: n })
}

struct ZeroOrOne {
    uint: uint,
}

export function (ZeroOrOne).generate(mutable rand: &rand::Rand, size: integer) -> reflect::Value {
    return reflect::value_of(ZeroOrOne { uint: rand.intn(2) as uint })
}

struct SmallUint {
    uint: uint,
}

export function (SmallUint).generate(mutable rand: &rand::Rand, size: integer) -> reflect::Value {
    return reflect::value_of(SmallUint { uint: rand.intn(1024) as uint })
}

//go:linkname check_aliasing_one_arg math/big.checkAliasingOneArg
// check_aliasing_one_arg checks if f returns a correct result when v and x alias.
// f is a function that takes x as an argument, doesn't modify it, sets v to the
// result, and returns v. It is the function signature of unbound methods like
// func (v *big.Int) m(x *big.Int) *big.Int
// v and x are two random Int values. v is randomized even if it will be
// overwritten to test for improper buffer reuse.
function check_aliasing_one_arg(mutable t: &testing::T, f: (&big::Int, &big::Int) -> &big::Int, v: &big::Int, x: &big::Int) -> boolean {
    let x1 = (&big::Int {}).set(x)
    let v1 = (&big::Int {}).set(x)
    {
        let out = f(v, x)
        if out != v {
            return false
        }
    }
    {
        let out = f(v1, v1)
        if out != v1 or not equal(v1, v) {
            t.logf("f(v, x) != f(x, x)")
            return false
        }
    }
    return equal(x, x1)
}

//go:linkname check_aliasing_two_args math/big.checkAliasingTwoArgs
// check_aliasing_two_args checks if f returns a correct result when any
// combination of v, x and y alias.
// f is a function that takes x and y as arguments, doesn't modify them, sets v
// to the result, and returns v. It is the function signature of unbound methods
// like
// func (v *big.Int) m(x, y *big.Int) *big.Int
// v, x and y are random Int values. v is randomized even if it will be
// overwritten to test for improper buffer reuse.
function check_aliasing_two_args(mutable t: &testing::T, f: (&big::Int, &big::Int, &big::Int) -> &big::Int, v: &big::Int, x: &big::Int, y: &big::Int) -> boolean {
    let x1 = (&big::Int {}).set(x)
    let y1 = (&big::Int {}).set(y)
    let mutable v1 = (&big::Int {}).set(v)
    {
        let out = f(v, x, y)
        if out == nil {
            return equal(x, x1) and equal(y, y1) and equal(v, v1)
        } else if out != v {
            return false
        }
    }
    v1.set(x)
    {
        let out = f(v1, v1, y)
        if out != v1 or not equal(v1, v) {
            t.logf("f(v, x, y) != f(x, x, y)")
            return false
        }
    }
    v1.set(y)
    {
        let out = f(v1, x, v1)
        if out != v1 or not equal(v1, v) {
            t.logf("f(v, x, y) != f(y, x, y)")
            return false
        }
    }
    v1.set(v)
    let y2 = (&big::Int {}).set(y)
    {
        let out = f(v, y, y2)
        if out == nil {
            return equal(y, y1) and equal(y2, y1) and equal(v, v1)
        } else if out != v {
            return false
        }
    }
    {
        let out = f(v1, y, y)
        if out != v1 or not equal(v1, v) {
            t.logf("f(v, y1, y2) != f(v, y, y)")
            return false
        }
    }
    v1.set(y)
    {
        let out = f(v1, v1, v1)
        if out != v1 or not equal(v1, v) {
            t.logf("f(v, y1, y2) != f(y, y, y)")
            return false
        }
    }
    return equal(x, x1) and equal(y, y1)
}

//go:linkname test_aliasing math/big.TestAliasing
export function test_aliasing(mutable t: &testing::T) {
    for (name, f) in {
        "Abs": function(v: BigInt, x: BigInt) -> boolean {
            return check_aliasing_one_arg(t, (&big::Int)::abs, v.int, x.int)
        },
        "Add": function(v: BigInt, x: BigInt, y: BigInt) -> boolean {
            return check_aliasing_two_args(t, (&big::Int)::add, v.int, x.int, y.int)
        },
        "And": function(v: BigInt, x: BigInt, y: BigInt) -> boolean {
            return check_aliasing_two_args(t, (&big::Int)::and, v.int, x.int, y.int)
        },
        "AndNot": function(v: BigInt, x: BigInt, y: BigInt) -> boolean {
            return check_aliasing_two_args(t, (&big::Int)::and_not, v.int, x.int, y.int)
        },
        "Div": function(v: BigInt, x: BigInt, y: NotZeroInt) -> boolean {
            return check_aliasing_two_args(t, (&big::Int)::div, v.int, x.int, y.int)
        },
        "Exp-XY": function(v: BigInt, x: BigInt, y: BigInt, z: NotZeroInt) -> boolean {
            return check_aliasing_two_args(t, function(mutable v: &big::Int, x: &big::Int, y: &big::Int) -> &big::Int {
                return v.exp(x, y, z.int)
            }, v.int, x.int, y.int)
        },
        "Exp-XZ": function(v: BigInt, x: BigInt, y: BigInt, z: NotZeroInt) -> boolean {
            return check_aliasing_two_args(t, function(mutable v: &big::Int, x: &big::Int, z: &big::Int) -> &big::Int {
                return v.exp(x, y.int, z)
            }, v.int, x.int, z.int)
        },
        "Exp-YZ": function(v: BigInt, x: BigInt, y: BigInt, z: NotZeroInt) -> boolean {
            return check_aliasing_two_args(t, function(mutable v: &big::Int, y: &big::Int, z: &big::Int) -> &big::Int {
                return v.exp(x.int, y, z)
            }, v.int, y.int, z.int)
        },
        "GCD": function(v: BigInt, x: BigInt, y: BigInt) -> boolean {
            return check_aliasing_two_args(t, function(mutable v: &big::Int, x: &big::Int, y: &big::Int) -> &big::Int {
                return v.gcd(nil, nil, x, y)
            }, v.int, x.int, y.int)
        },
        "GCD-X": function(v: BigInt, x: BigInt, y: BigInt) -> boolean {
            let mutable a = &big::Int {}
            let b = &big::Int {}
            return check_aliasing_two_args(t, function(v: &big::Int, x: &big::Int, y: &big::Int) -> &big::Int {
                a.gcd(v, b, x, y)
                return v
            }, v.int, x.int, y.int)
        },
        "GCD-Y": function(v: BigInt, x: BigInt, y: BigInt) -> boolean {
            let mutable a = &big::Int {}
            let b = &big::Int {}
            return check_aliasing_two_args(t, function(v: &big::Int, x: &big::Int, y: &big::Int) -> &big::Int {
                a.gcd(b, v, x, y)
                return v
            }, v.int, x.int, y.int)
        },
        "Lsh": function(v: BigInt, x: BigInt, n: SmallUint) -> boolean {
            return check_aliasing_one_arg(t, function(mutable v: &big::Int, x: &big::Int) -> &big::Int {
                return v.lsh(x, n.uint)
            }, v.int, x.int)
        },
        "Mod": function(v: BigInt, x: BigInt, y: NotZeroInt) -> boolean {
            return check_aliasing_two_args(t, (&big::Int)::mod, v.int, x.int, y.int)
        },
        "ModInverse": function(v: BigInt, x: BigInt, y: NotZeroInt) -> boolean {
            return check_aliasing_two_args(t, (&big::Int)::mod_inverse, v.int, x.int, y.int)
        },
        "ModSqrt": function(v: BigInt, x: BigInt, p: Prime) -> boolean {
            return check_aliasing_two_args(t, (&big::Int)::mod_sqrt, v.int, x.int, p.int)
        },
        "Mul": function(v: BigInt, x: BigInt, y: BigInt) -> boolean {
            return check_aliasing_two_args(t, (&big::Int)::mul, v.int, x.int, y.int)
        },
        "Neg": function(v: BigInt, x: BigInt) -> boolean {
            return check_aliasing_one_arg(t, (&big::Int)::neg, v.int, x.int)
        },
        "Not": function(v: BigInt, x: BigInt) -> boolean {
            return check_aliasing_one_arg(t, (&big::Int)::not, v.int, x.int)
        },
        "Or": function(v: BigInt, x: BigInt, y: BigInt) -> boolean {
            return check_aliasing_two_args(t, (&big::Int)::or, v.int, x.int, y.int)
        },
        "Quo": function(v: BigInt, x: BigInt, y: NotZeroInt) -> boolean {
            return check_aliasing_two_args(t, (&big::Int)::quo, v.int, x.int, y.int)
        },
        "Rand": function(v: BigInt, x: BigInt, seed: int64) -> boolean {
            return check_aliasing_one_arg(t, function(mutable v: &big::Int, x: &big::Int) -> &big::Int {
                let rnd = rand::new(rand::new_source(seed))
                return v.rand(rnd, x)
            }, v.int, x.int)
        },
        "Rem": function(v: BigInt, x: BigInt, y: NotZeroInt) -> boolean {
            return check_aliasing_two_args(t, (&big::Int)::rem, v.int, x.int, y.int)
        },
        "Rsh": function(v: BigInt, x: BigInt, n: SmallUint) -> boolean {
            return check_aliasing_one_arg(t, function(mutable v: &big::Int, x: &big::Int) -> &big::Int {
                return v.rsh(x, n.uint)
            }, v.int, x.int)
        },
        "Set": function(v: BigInt, x: BigInt) -> boolean {
            return check_aliasing_one_arg(t, (&big::Int)::set, v.int, x.int)
        },
        "SetBit": function(v: BigInt, x: BigInt, i: SmallUint, b: ZeroOrOne) -> boolean {
            return check_aliasing_one_arg(t, function(mutable v: &big::Int, x: &big::Int) -> &big::Int {
                return v.set_bit(x, i.uint as integer, b.uint)
            }, v.int, x.int)
        },
        "Sqrt": function(v: BigInt, x: PositiveInt) -> boolean {
            return check_aliasing_one_arg(t, (&big::Int)::sqrt, v.int, x.int)
        },
        "Sub": function(v: BigInt, x: BigInt, y: BigInt) -> boolean {
            return check_aliasing_two_args(t, (&big::Int)::sub, v.int, x.int, y.int)
        },
        "Xor": function(v: BigInt, x: BigInt, y: BigInt) -> boolean {
            return check_aliasing_two_args(t, (&big::Int)::xor, v.int, x.int, y.int)
        },
    } {
        t.run(name, function(mutable t: &testing::T) {
            let mutable scale = 1.0
            when name is {
                "ModInverse" | "GCD-Y" | "GCD-X" => {
                    scale /= 5
                }
                "Rand" => {
                    scale /= 10
                }
                "Exp-XZ" | "Exp-XY" | "Exp-YZ" => {
                    scale /= 50
                }
                "ModSqrt" => {
                    scale /= 500
                }
            }
            {
                let err = quick::check(f, &quick::Config { max_count_scale: scale })
                if err != nil {
                    t.error(err)
                }
            }
        })
    }
    t.run("Issue72043a", function(t: &testing::T) {
        let mutable v = (&big::Int {}).set_bytes([
            0x4b, 0xd2, 0x7a, 0x6c, 0xb3, 0x16, 0x5a, 0xf3, 0xa0, 0x45, 0x2b, 0xbe, 0x38, 0xba, 0x18,
            0xb8, 0x70, 0xbb, 0xde, 0xd2, 0x20, 0xe9, 0xb9, 0x9d, 0x1d, 0xc6, 0x3e, 0xa, 0xa5, 0x60,
            0x11, 0xcc, 0xb8, 0xff, 0x8e, 0x62
        ])
        let x = (&big::Int {}).set_bytes([0xb, 0x40, 0x70, 0x8b, 0x64, 0x78, 0x29, 0x9e, 0xd0])
        let y = (&big::Int {}).set_bytes([0x1])
        let z = (&big::Int {}).set_bytes([
            0xe, 0x91, 0x4d, 0xaa, 0x69, 0x60, 0x51, 0x42, 0x9, 0xa1, 0xf6, 0xfa, 0x5, 0x97, 0x1c,
            0x5e, 0x18, 0xaa, 0x91, 0x87, 0x1f, 0xe4, 0x70, 0x84, 0x54, 0x97, 0x3a, 0xc9, 0xe1, 0x92,
            0xd4, 0xf3, 0xdf, 0x79, 0x90, 0x18, 0xdd, 0xdf, 0x19, 0x44, 0xf3, 0xf, 0x9d, 0xa6, 0xf, 0xd9
        ])
        v.exp(x, y, z)
    })
    t.run("Issue72043b", function(t: &testing::T) {
        let mutable v = (&big::Int {}).set_bytes([
            0x1, 0x6b, 0x8a, 0x26, 0x2, 0x1d, 0x3b, 0x4, 0x8d, 0x81, 0x85, 0xdb, 0x78, 0x4e, 0x81,
            0xb7, 0xa7, 0xc0, 0x6e, 0xe7, 0xa0, 0xa, 0x54, 0x39, 0x3e, 0xa8, 0xb1, 0xe0, 0x0, 0xdb,
            0x5a, 0x45, 0xde, 0xbf, 0xe2, 0xc8, 0x4d, 0x2b, 0x80, 0x65, 0x73, 0x5d, 0x6d, 0x65, 0x40,
            0x50, 0xd4, 0x8
        ])
        let x = (&big::Int {}).set_bytes([
            0x7, 0xd6, 0x79, 0xc5, 0x30, 0xc2, 0x1f, 0x39, 0x5e, 0x3d, 0xd2, 0x52, 0xc6, 0xfb, 0xa7,
            0xe2, 0x8a, 0x37, 0xdd
        ])
        let y = (&big::Int {}).set_bytes([0x1])
        let z = (&big::Int {}).set_bytes([
            0x1c, 0x44, 0xba, 0x75, 0xfa, 0xe5, 0x3a, 0x56, 0xc0, 0x94, 0xa, 0x1e, 0x8f, 0xbd, 0xad,
            0xdb, 0x17, 0xb8, 0x2b, 0x46, 0xf8, 0x69, 0xc1, 0x54, 0x25, 0x68, 0x53, 0xb5, 0xd5, 0x89,
            0x6c, 0x16, 0xef, 0xf2, 0x83, 0x3e, 0x55, 0xa7, 0x54, 0x32, 0xbd, 0xa7, 0x70, 0x13, 0xa4,
            0xfa
        ])
        v.exp(x, y, z)
    })
    t.run("Issue72043c", function(t: &testing::T) {
        let mutable v = (&big::Int {}).set_bytes([
            0x2, 0x2a, 0xfc, 0x65, 0xc2, 0x66, 0xb1, 0x63, 0x56, 0xaf, 0x5c, 0x6, 0x4a, 0x19, 0x82,
            0x6b, 0xaa, 0x90, 0x57, 0xd9, 0xd0, 0x3e, 0x83, 0xc8, 0x2a, 0x85, 0xe0
        ])
        let x = (&big::Int {}).set_bytes([
            0x8, 0x6f, 0xc5, 0x74, 0x83, 0x56, 0xa5, 0x6e, 0xfe, 0x7b, 0x32, 0xfb, 0x69, 0x4, 0x3,
            0x51, 0xf5, 0x2c, 0x41, 0x7, 0xf7, 0xbb, 0x89, 0x8e
        ])
        let y = (&big::Int {}).set_bytes([0x1])
        let z = (&big::Int {}).set_bytes([
            0x34, 0xe1, 0x5f, 0xd0, 0xa7, 0xf8, 0x34, 0x7c, 0x3c, 0x63, 0x82, 0x1e, 0xc3, 0x84, 0x9f,
            0xa, 0x70, 0x22, 0xd3, 0xc8, 0x24, 0x64, 0x2b, 0xd7, 0x59, 0x20, 0xf2, 0xdd, 0xb5, 0xb2,
            0xfa, 0x11, 0x2e, 0x98, 0x95
        ])
        v.exp(x, y, z)
    })
}

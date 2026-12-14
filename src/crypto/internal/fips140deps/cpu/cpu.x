// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140deps/cpu/cpu.go
module cpu

import internal.cpu
import internal.goarch

export const BIG_ENDIAN = goarch::BIG_ENDIAN

export const AMD64 = goarch::IS_AMD64 == 1

export const ARM64 = goarch::IS_ARM64 == 1

export const PPC64 = goarch::IS_PPC64 == 1

export const PPC64LE = goarch::IS_PPC64LE == 1

export let arm64_has_aes = cpu::arm64.has_aes

export let arm64_has_pmull = cpu::arm64.has_pmull

export let arm64_has_sha2 = cpu::arm64.has_sha2

export let arm64_has_sha512 = cpu::arm64.has_sha512

export let arm64_has_sha3 = cpu::arm64.has_sha3

export let loong64_has_lsx = cpu::loong64.has_lsx

export let loong64_has_lasx = cpu::loong64.has_lasx

export let riscv64_has_v = cpu::riscv64.has_v

export let s390_x_has_aes = cpu::s390_x.has_aes

export let s390_x_has_aescbc = cpu::s390_x.has_aescbc

export let s390_x_has_aesctr = cpu::s390_x.has_aesctr

export let s390_x_has_aesgcm = cpu::s390_x.has_aesgcm

export let s390_x_has_ecdsa = cpu::s390_x.has_ecdsa

export let s390_x_has_ghash = cpu::s390_x.has_ghash

export let s390_x_has_sha256 = cpu::s390_x.has_sha256

export let s390_x_has_sha3 = cpu::s390_x.has_sha3

export let s390_x_has_sha512 = cpu::s390_x.has_sha512

export let x86_has_aes = cpu::x86.has_aes

export let x86_has_adx = cpu::x86.has_adx

export let x86_has_avx = cpu::x86.has_avx

export let x86_has_avx2 = cpu::x86.has_avx2

export let x86_has_bmi2 = cpu::x86.has_bmi2

export let x86_has_pclmulqdq = cpu::x86.has_pclmulqdq

export let x86_has_sha = cpu::x86.has_sha

export let x86_has_sse41 = cpu::x86.has_sse41

export let x86_has_ssse3 = cpu::x86.has_ssse3

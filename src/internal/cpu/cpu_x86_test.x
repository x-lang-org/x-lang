// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build 386 || amd64

// Translated from go1.27.5 src/internal/cpu/cpu_x86_test.go
module cpu_test

import internal.cpu as .
import internal.godebug
import testing

export function test_x86if_avx2has_avx(mutable t: &testing::T) {
    if x86.has_avx2 and not x86.has_avx {
        t.common.fatalf("HasAVX expected true when HasAVX2 is true, got false")
    }
}

export function test_x86if_avx512_fhas_avx2(mutable t: &testing::T) {
    if x86.has_avx512_f and not x86.has_avx2 {
        t.common.fatalf("HasAVX2 expected true when HasAVX512F is true, got false")
    }
}

export function test_x86if_avx512_b_whas_avx512_f(mutable t: &testing::T) {
    if x86.has_avx512_bw and not x86.has_avx512_f {
        t.common.fatalf("HasAVX512F expected true when HasAVX512BW is true, got false")
    }
}

export function test_x86if_avx512_v_lhas_avx512_f(mutable t: &testing::T) {
    if x86.has_avx512_vl and not x86.has_avx512_f {
        t.common.fatalf("HasAVX512F expected true when HasAVX512VL is true, got false")
    }
}

export function test_disable_sse3(mutable t: &testing::T) {
    if get_goamd64level() > 1 {
        t.common.skip("skipping test: can't run on GOAMD64>v1 machines")
    }
    run_debug_options_test(t, "TestSSE3DebugOption", "cpu.sse3=off")
}

export function test_sse3_debug_option(mutable t: &testing::T) {
    must_have_debug_options_support(t)
    if godebug::new("#cpu.sse3").value() != "off" {
        t.common.skipf("skipping test: GODEBUG=cpu.sse3=off not set")
    }
    let want = false
    {
        let got = x86.has_sse3
        if got != want {
            t.common.errorf("X86.HasSSE3 expected %v, got %v", want, got)
        }
    }
}

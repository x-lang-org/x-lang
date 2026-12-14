// errorcheck -0 -m -l
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis for *struct function parameters.
// Note companion strict_param2 checks struct function parameters with similar tests.

// X 0.0.1 — test/escape_struct_param1.x
module notmain

export let mutable ssink: &string

export struct U {
    sp_field: &string,
    spp_field: &&string,
}

export struct V {
    u_field: U,
    up_field: &U,
    upp_field: &&U,
}

export function (u: &U).sp() -> &string {
    return u.sp_field
}

export function (u: &U).spp() -> &&string {
    return u.spp_field
}

export function (u: &U).sp_pi() -> &string {
    return *u.spp_field
}

function t_sp_pi() {
    let mutable s = "cat"
    let mutable ps = &s
    let pps = &ps
    let mutable pu = &U { sp_field: ps, spp_field: pps }
    ssink = pu.sp_pi()
}

function ti_spp() {
    let mutable s = "cat"
    let mutable ps = &s
    let pps = &ps
    let mutable pu = &U { sp_field: ps, spp_field: pps }
    ssink = *pu.spp()
}

// BAD: need fine-grained (field-sensitive) analysis to avoid spurious escape of ps
function t_sp() {
    let mutable s = "cat"
    let mutable ps = &s
    let pps = &ps
    let mutable pu = &U { sp_field: ps, spp_field: pps }
    ssink = pu.sp()
}

function (v: &V).u() -> U {
    return v.u_field
}

export function (v: &V).up() -> &U {
    return v.up_field
}

export function (v: &V).upp() -> &&U {
    return v.upp_field
}

export function (v: &V).up_pia() -> &U {
    return *v.upp_field
}

export function (mutable v: &V).up_pib() -> &U {
    return *v.upp()
}

export function (v: &V).us_pa() -> &string {
    return v.u_field.sp_field
}

export function (mutable v: &V).us_pb() -> &string {
    return v.u().sp_field
}

export function (v: &V).usp_pia() -> &string {
    return *v.u_field.spp_field
}

export function (mutable v: &V).usp_pib() -> &string {
    return v.u_field.sp_pi()
}

export function (v: &V).u_pi_s_pa() -> &string {
    return v.up_field.sp_field
}

export function (mutable v: &V).u_pi_s_pb() -> &string {
    return v.up_field.sp()
}

export function (mutable v: &V).u_pi_s_pc() -> &string {
    return v.up().sp_field
}

export function (mutable v: &V).u_pi_s_pd() -> &string {
    return v.up().sp()
}

// BAD: need fine-grained (field-sensitive) analysis to avoid spurious escape of all but &s3
function t_u_pi_s_pa() {
    let mutable s1 = "ant"
    let mutable s2 = "bat"
    let mutable s3 = "cat"
    let mutable s4 = "dog"
    let mutable s5 = "emu"
    let mutable s6 = "fox"
    let mutable ps2 = &s2
    let mutable ps4 = &s4
    let mutable ps6 = &s6
    let u1 = U { sp_field: &s1, spp_field: &ps2 }
    let u2 = &U { sp_field: &s3, spp_field: &ps4 }
    let mutable u3 = &U { sp_field: &s5, spp_field: &ps6 }
    let mutable v = &V { u_field: u1, up_field: u2, upp_field: &u3 }
    ssink = v.u_pi_s_pa()
}

// BAD: need fine-grained (field-sensitive) analysis to avoid spurious escape of all but &s3
function t_u_pi_s_pb() {
    let mutable s1 = "ant"
    let mutable s2 = "bat"
    let mutable s3 = "cat"
    let mutable s4 = "dog"
    let mutable s5 = "emu"
    let mutable s6 = "fox"
    let mutable ps2 = &s2
    let mutable ps4 = &s4
    let mutable ps6 = &s6
    let u1 = U { sp_field: &s1, spp_field: &ps2 }
    let u2 = &U { sp_field: &s3, spp_field: &ps4 }
    let mutable u3 = &U { sp_field: &s5, spp_field: &ps6 }
    let mutable v = &V { u_field: u1, up_field: u2, upp_field: &u3 }
    ssink = v.u_pi_s_pb()
}

// BAD: need fine-grained (field-sensitive) analysis to avoid spurious escape of all but &s3
function t_u_pi_s_pc() {
    let mutable s1 = "ant"
    let mutable s2 = "bat"
    let mutable s3 = "cat"
    let mutable s4 = "dog"
    let mutable s5 = "emu"
    let mutable s6 = "fox"
    let mutable ps2 = &s2
    let mutable ps4 = &s4
    let mutable ps6 = &s6
    let u1 = U { sp_field: &s1, spp_field: &ps2 }
    let u2 = &U { sp_field: &s3, spp_field: &ps4 }
    let mutable u3 = &U { sp_field: &s5, spp_field: &ps6 }
    let mutable v = &V { u_field: u1, up_field: u2, upp_field: &u3 }
    ssink = v.u_pi_s_pc()
}

// BAD: need fine-grained (field-sensitive) analysis to avoid spurious escape of all but &s3
function t_u_pi_s_pd() {
    let mutable s1 = "ant"
    let mutable s2 = "bat"
    let mutable s3 = "cat"
    let mutable s4 = "dog"
    let mutable s5 = "emu"
    let mutable s6 = "fox"
    let mutable ps2 = &s2
    let mutable ps4 = &s4
    let mutable ps6 = &s6
    let u1 = U { sp_field: &s1, spp_field: &ps2 }
    let u2 = &U { sp_field: &s3, spp_field: &ps4 }
    let mutable u3 = &U { sp_field: &s5, spp_field: &ps6 }
    let mutable v = &V { u_field: u1, up_field: u2, upp_field: &u3 }
    ssink = v.u_pi_s_pd()
}

export function (v: V).u_pi_sp_pia() -> &string {
    return *v.up_field.spp_field
}

export function (mutable v: V).u_pi_sp_pib() -> &string {
    return v.up_field.sp_pi()
}

export function (mutable v: V).u_pi_sp_pic() -> &string {
    return *v.up().spp_field
}

export function (mutable v: V).u_pi_sp_pid() -> &string {
    return v.up().sp_pi()
}

// BAD: need fine-grained (field-sensitive) analysis to avoid spurious escape of all but &s4
function t_u_pi_sp_pia() {
    let mutable s1 = "ant"
    let mutable s2 = "bat"
    let mutable s3 = "cat"
    let mutable s4 = "dog"
    let mutable s5 = "emu"
    let mutable s6 = "fox"
    let mutable ps2 = &s2
    let mutable ps4 = &s4
    let mutable ps6 = &s6
    let u1 = U { sp_field: &s1, spp_field: &ps2 }
    let u2 = &U { sp_field: &s3, spp_field: &ps4 }
    let mutable u3 = &U { sp_field: &s5, spp_field: &ps6 }
    let v = &V { u_field: u1, up_field: u2, upp_field: &u3 }
    ssink = v.u_pi_sp_pia()
}

// BAD: need fine-grained (field-sensitive) analysis to avoid spurious escape of all but &s4
function t_u_pi_sp_pib() {
    let mutable s1 = "ant"
    let mutable s2 = "bat"
    let mutable s3 = "cat"
    let mutable s4 = "dog"
    let mutable s5 = "emu"
    let mutable s6 = "fox"
    let mutable ps2 = &s2
    let mutable ps4 = &s4
    let mutable ps6 = &s6
    let u1 = U { sp_field: &s1, spp_field: &ps2 }
    let u2 = &U { sp_field: &s3, spp_field: &ps4 }
    let mutable u3 = &U { sp_field: &s5, spp_field: &ps6 }
    let v = &V { u_field: u1, up_field: u2, upp_field: &u3 }
    ssink = v.u_pi_sp_pib()
}

// BAD: need fine-grained (field-sensitive) analysis to avoid spurious escape of all but &s4
function t_u_pi_sp_pic() {
    let mutable s1 = "ant"
    let mutable s2 = "bat"
    let mutable s3 = "cat"
    let mutable s4 = "dog"
    let mutable s5 = "emu"
    let mutable s6 = "fox"
    let mutable ps2 = &s2
    let mutable ps4 = &s4
    let mutable ps6 = &s6
    let u1 = U { sp_field: &s1, spp_field: &ps2 }
    let u2 = &U { sp_field: &s3, spp_field: &ps4 }
    let mutable u3 = &U { sp_field: &s5, spp_field: &ps6 }
    let v = &V { u_field: u1, up_field: u2, upp_field: &u3 }
    ssink = v.u_pi_sp_pic()
}

// BAD: need fine-grained (field-sensitive) analysis to avoid spurious escape of all but &s4
function t_u_pi_sp_pid() {
    let mutable s1 = "ant"
    let mutable s2 = "bat"
    let mutable s3 = "cat"
    let mutable s4 = "dog"
    let mutable s5 = "emu"
    let mutable s6 = "fox"
    let mutable ps2 = &s2
    let mutable ps4 = &s4
    let mutable ps6 = &s6
    let u1 = U { sp_field: &s1, spp_field: &ps2 }
    let u2 = &U { sp_field: &s3, spp_field: &ps4 }
    let mutable u3 = &U { sp_field: &s5, spp_field: &ps6 }
    let v = &V { u_field: u1, up_field: u2, upp_field: &u3 }
    ssink = v.u_pi_sp_pid()
}

export function (v: &V).up_pi_sp_pia() -> &string {
    return *(*v.upp_field).spp_field
}

// This test isolates the one value that needs to escape, not because
// it distinguishes fields but because it knows that &s6 is the only
// value reachable by two indirects from v.
// The test depends on the level cap in the escape analysis tags
// being able to encode that fact.
function t_up_pi_sp_pia() {
    let mutable s1 = "ant"
    let mutable s2 = "bat"
    let mutable s3 = "cat"
    let mutable s4 = "dog"
    let mutable s5 = "emu"
    let mutable s6 = "fox"
    let mutable ps2 = &s2
    let mutable ps4 = &s4
    let mutable ps6 = &s6
    let u1 = U { sp_field: &s1, spp_field: &ps2 }
    let u2 = &U { sp_field: &s3, spp_field: &ps4 }
    let mutable u3 = &U { sp_field: &s5, spp_field: &ps6 }
    let mutable v = &V { u_field: u1, up_field: u2, upp_field: &u3 }
    ssink = v.up_pi_sp_pia()
}

// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !race
// Dummy race detection API, used when not built with -race.

// X 0.0.2 — src/runtime/race0.x
module runtime

import unsafe

const RACEENABLED_inner = false

//x:linkname race_read_object_pc runtime.raceReadObjectPC
function race_read_object_pc(t: &Type, addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr) {
    throw("race")
}

//x:linkname race_write_object_pc runtime.raceWriteObjectPC
function race_write_object_pc(t: &Type, addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr) {
    throw("race")
}

function raceinit() -> (uintptr, uintptr) {
    throw("race")
    return (0, 0)
}

function racefini() {
    throw("race")
}

function raceproccreate() -> uintptr {
    throw("race")
    return 0
}

function raceprocdestroy(ctx: uintptr) {
    throw("race")
}

function racemapshadow(addr: unsafe::Pointer, size: uintptr) {
    throw("race")
}

function racewritepc(addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr) {
    throw("race")
}

function racereadpc(addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr) {
    throw("race")
}

function racereadrangepc(addr: unsafe::Pointer, sz: uintptr, callerpc: uintptr, pc: uintptr) {
    throw("race")
}

function racewriterangepc(addr: unsafe::Pointer, sz: uintptr, callerpc: uintptr, pc: uintptr) {
    throw("race")
}

function raceacquire(addr: unsafe::Pointer) {
    throw("race")
}

function raceacquireg(gp: &G_inner, addr: unsafe::Pointer) {
    throw("race")
}

function raceacquirectx(racectx: uintptr, addr: unsafe::Pointer) {
    throw("race")
}

function racerelease(addr: unsafe::Pointer) {
    throw("race")
}

function racereleaseg(gp: &G_inner, addr: unsafe::Pointer) {
    throw("race")
}

function racereleaseacquire(addr: unsafe::Pointer) {
    throw("race")
}

function racereleaseacquireg(gp: &G_inner, addr: unsafe::Pointer) {
    throw("race")
}

function racereleasemerge(addr: unsafe::Pointer) {
    throw("race")
}

function racereleasemergeg(gp: &G_inner, addr: unsafe::Pointer) {
    throw("race")
}

function racefingo() {
    throw("race")
}

function racemalloc(p: unsafe::Pointer, sz: uintptr) {
    throw("race")
}

function racefree(p: unsafe::Pointer, sz: uintptr) {
    throw("race")
}

function racegostart(pc: uintptr) -> uintptr {
    throw("race")
    return 0
}

function racegoend() {
    throw("race")
}

function racectxstart(spawnctx: uintptr, racectx: uintptr) -> uintptr {
    throw("race")
    return 0
}

function racectxend(racectx: uintptr) {
    throw("race")
}

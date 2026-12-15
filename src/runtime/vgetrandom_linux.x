// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && (amd64 || arm64 || arm64be || ppc64 || ppc64le || loong64 || s390x)

// X 0.0.3 — src/runtime/vgetrandom_linux.x
module runtime

import internal.cpu
import internal.goexperiment
import unsafe

//x:noescape
extern function vgetrandom1(buf: &byte, length: uintptr, flags: uint32, state: uintptr, state_size: uintptr) -> integer

//x:linkname vgetrandom_alloc runtime.vgetrandomAlloc
let mutable vgetrandom_alloc: struct { states: [uintptr], states_lock: Mutex_inner, state_size: uintptr, mmap_prot: int32, mmap_flags: int32 }

//x:linkname vgetrandom_init runtime.vgetrandomInit
function vgetrandom_init() {
    if vdso_getrandom_sym == 0 {
        return
    }
    let mutable params = struct { export size_of_opaque_state: uint32, export mmap_prot: uint32, export mmap_flags: uint32, reserved: [uint32; 13] } {}
    if vgetrandom1(nil, 0, 0, (&params) as unsafe::Pointer as uintptr, ~(0 as uintptr)) != 0 {
        return
    }
    vgetrandom_alloc.state_size = params.size_of_opaque_state as uintptr
    vgetrandom_alloc.mmap_prot = params.mmap_prot as int32
    vgetrandom_alloc.mmap_flags = params.mmap_flags as int32
    lock_init(&vgetrandom_alloc.states_lock, LOCK_RANK_VGETRANDOM)
}

//x:linkname vgetrandom_get_state runtime.vgetrandomGetState
function vgetrandom_get_state() -> uintptr {
    lock_inner(&vgetrandom_alloc.states_lock)
    if vgetrandom_alloc.states.length() == 0 {
        let mutable num = num_cpu_startup as uintptr
        let state_size_cache_aligned = (vgetrandom_alloc.state_size + cpu::cache_line_size - 1) & ~(cpu::cache_line_size - 1)
        let alloc_size = (num * state_size_cache_aligned + phys_page_size_inner - 1) & ~(phys_page_size_inner - 1)
        num = phys_page_size_inner / state_size_cache_aligned * (alloc_size / phys_page_size_inner)
        let (p, err) = mmap_inner(nil, alloc_size, vgetrandom_alloc.mmap_prot, vgetrandom_alloc.mmap_flags, -1, 0)
        if err != 0 {
            unlock_inner(&vgetrandom_alloc.states_lock)
            return 0
        }
        set_vma_name(p, alloc_size, "getrandom states")
        let mutable new_block = p as uintptr
        if vgetrandom_alloc.states == nil {
            vgetrandom_alloc.states = ([uintptr])::with_capacity(num)
        }
        {
            let mutable i = 0 as uintptr
            while i < num {
                if (new_block & (phys_page_size_inner - 1)) + vgetrandom_alloc.state_size > phys_page_size_inner {
                    new_block = (new_block + phys_page_size_inner - 1) & ~(phys_page_size_inner - 1)
                }
                vgetrandom_alloc.states = vgetrandom_alloc.states.appending(new_block)
                new_block += state_size_cache_aligned
                i += 1
            }
        }
    }
    let state = vgetrandom_alloc.states[vgetrandom_alloc.states.length() - 1]
    vgetrandom_alloc.states = vgetrandom_alloc.states[..<vgetrandom_alloc.states.length() - 1]
    unlock_inner(&vgetrandom_alloc.states_lock)
    return state
}

//x:linkname vgetrandom_destroy runtime.vgetrandomDestroy
// Free vgetrandom state from the M (if any) prior to destroying the M.
// This may allocate, so it must have a P.
function vgetrandom_destroy(mp: &M_inner) {
    if mp.m_os.vgetrandom_state == 0 {
        return
    }
    lock_inner(&vgetrandom_alloc.states_lock)
    vgetrandom_alloc.states = vgetrandom_alloc.states.appending(mp.m_os.vgetrandom_state)
    unlock_inner(&vgetrandom_alloc.states_lock)
}

// This is exported for use in internal/syscall/unix as well as x/sys/unix.
//x:linkname vgetrandom runtime.vgetrandom
function vgetrandom(p: [byte], flags: uint32) -> (integer, boolean) {
    if vgetrandom_alloc.state_size == 0 {
        return (-1, false)
    }
    let gp = getg_inner()
    if goexperiment::RUNTIME_SECRET and gp.secret > 0 {
        secret_erase_registers()
    }
    let mutable mp = getg_inner().m
    if mp.m_os.vgetrandom_state == 0 {
        mp.locks += 1
        let state = vgetrandom_get_state()
        mp.locks -= 1
        if state == 0 {
            return (-1, false)
        }
        mp.m_os.vgetrandom_state = state
    }
    return (vgetrandom1(unsafe::slice_data(p), p.length() as uintptr, flags, mp.m_os.vgetrandom_state, vgetrandom_alloc.state_size), true)
}

// X standard library: architecture-independent helpers for core::arch
// families (module archmisc)
//
// This module holds operations that do not belong to one of the per-target
// arch modules:
//   * wasm linear memory model: a Memory record with page-grow/size, plus the
//     wasm memory.atomic.wait32/wait64/notify operations over a block of
//     memory (real condition-variable implementation using sync/threadx);
//   * feature-detection helpers reporting the capabilities of the running
//     host X runtime rather than a specific target ISA;
//   * target family predicates (wasm/nvptx/amdgpu/s390x/powerpc/riscv/mips).
//
// Memory is an X list of bytes ([integer] 0..255) plus a page count; wasm
// pages are 65536 bytes.  Atomic wait uses a wait table keyed by address:
// waiters park on a condition variable while the memory word is unchanged
// and wake when memory.atomic.notify is called for the address.

module archmisc

import bytes
import errors
import math
import os
import sync
import thread
import threadx
import time

constant ARCHMISC_WASM_PAGE_SIZE = 65536
constant ARCHMISC_WASM_WAIT_INDEFINITE = -1
constant ARCHMISC_WASM_WAIT_TIMED_OUT = 2
constant ARCHMISC_WASM_WAIT_NOT_EQUAL = 1
constant ARCHMISC_WASM_WAIT_OK = 0

record ArchMemory {
    data: [integer],
    pages: integer,
}

record WaitWaiter {
    address: integer,
    generation: [integer],
}

record WaitSlot {
    address: integer,
    cond: Condvar,
    mutex: SyncMutex,
    generation: [integer],
    waiters: integer,
    wake_budget: integer,
}

// The shared wait table for wasm atomic wait/notify.
constant ARCHMISC_WAIT_SLOTS: [WaitSlot] = []

// ---- wasm memory ----------------------------------------------------------

function archmisc_memory_new(initial_pages: integer) -> Result<ArchMemory, Error> {
    if initial_pages < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "archmisc.memory_new: initial page count must not be negative"))
    }
    let mutable data: [integer] = []
    let total = initial_pages * ARCHMISC_WASM_PAGE_SIZE
    let mutable i = 0
    while i < total {
        data.push(0)
        i += 1
    }
    return Result.ok(value: ArchMemory(data: data, pages: initial_pages))
}

// memory.size: current size in wasm pages.
function archmisc_memory_size(memory: ArchMemory) -> integer {
    return memory.pages
}

// memory.grow: grows by delta pages (zero-filled) and returns the previous
// size in pages, or -1 on failure (negative delta or exceeding max_pages when
// max_pages >= 0).
function archmisc_memory_grow(mutable memory: ArchMemory, delta: integer, max_pages: integer = -1) -> integer {
    if delta < 0 then {
        return -1
    }
    let previous = memory.pages
    let next = previous + delta
    if max_pages >= 0 and next > max_pages then {
        return -1
    }
    let extra = delta * ARCHMISC_WASM_PAGE_SIZE
    let mutable i = 0
    while i < extra {
        memory.data.push(0)
        i += 1
    }
    memory.pages = next
    return previous
}

// Reads the little-endian 32-bit word at byte offset (0 if out of range).
function archmisc_memory_load32(memory: ArchMemory, offset: integer) -> integer {
    let mutable value = 0
    let mutable k = 0
    while k < 4 {
        let mutable byte = 0
        if offset + k >= 0 and offset + k < memory.data.length() then {
            byte = memory.data[offset + k]
        }
        value = value | ((byte & 255) << (8 * k))
        k += 1
    }
    return value
}

function archmisc_memory_load64(memory: ArchMemory, offset: integer) -> integer {
    let mutable low = 0
    let mutable high = 0
    let mutable k = 0
    while k < 8 {
        let mutable byte = 0
        if offset + k >= 0 and offset + k < memory.data.length() then {
            byte = memory.data[offset + k] & 255
        }
        if k < 4 then {
            low = low | (byte << (8 * k))
        } else {
            high = high | (byte << (8 * (k - 4)))
        }
        k += 1
    }
    return (high << 32) | low
}

function archmisc_memory_store32(mutable memory: ArchMemory, offset: integer, value: integer) {
    let mutable k = 0
    while k < 4 {
        if offset + k >= 0 and offset + k < memory.data.length() then {
            memory.data[offset + k] = (value >> (8 * k)) & 255
        }
        k += 1
    }
}

function archmisc_memory_store64(mutable memory: ArchMemory, offset: integer, value: integer) {
    let mutable k = 0
    while k < 8 {
        if offset + k >= 0 and offset + k < memory.data.length() then {
            memory.data[offset + k] = (value >> (8 * k)) & 255
        }
        k += 1
    }
}

// ---- wasm atomic wait / notify --------------------------------------------

function archmisc_wait_slot(address: integer) -> WaitSlot {
    let mutable i = 0
    while i < ARCHMISC_WAIT_SLOTS.length() {
        let slot = ARCHMISC_WAIT_SLOTS[i]
        if slot.address == address then {
            return slot
        }
        i += 1
    }
    let created = WaitSlot(
        address: address,
        cond: threadx.condvar_new(),
        mutex: sync.mutex(),
        generation: [0],
        waiters: 0,
        wake_budget: 0)
    ARCHMISC_WAIT_SLOTS.push(created)
    return created
}

function archmisc_wait_slot_exists(address: integer) -> boolean {
    let mutable i = 0
    while i < ARCHMISC_WAIT_SLOTS.length() {
        if ARCHMISC_WAIT_SLOTS[i].address == address then {
            return true
        }
        i += 1
    }
    return false
}

// memory.atomic.wait32: waits while the 32-bit word at `offset` equals
// `expected` (with timeout in nanoseconds; negative waits indefinitely).
// Returns 0 = ok (woken by notify), 1 = not-equal (word differs), 2 = timed
// out.  Waiters park on a per-address condition variable; notify wakes at
// most `count` of them through a wake budget consumed by the woken waiters.
function archmisc_memory_atomic_wait32(memory: ArchMemory, offset: integer, expected: integer, timeout_ns: integer) -> integer {
    let current = archmisc_memory_load32(memory, offset)
    if current != expected then {
        return ARCHMISC_WASM_WAIT_NOT_EQUAL
    }
    let mutable slot = archmisc_wait_slot(offset)
    when sync.mutex_lock(slot.mutex) is {
        Result.error(problem: e) => { return ARCHMISC_WASM_WAIT_TIMED_OUT }
        Result.ok(value: _) => { }
    }
    // Re-check under the wait-table mutex: a concurrent notify or store may
    // have changed the word before we parked.
    if archmisc_memory_load32(memory, offset) != expected then {
        when sync.mutex_unlock(slot.mutex) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { }
        }
        return ARCHMISC_WASM_WAIT_NOT_EQUAL
    }
    let generation = slot.generation[0]
    slot.waiters = slot.waiters + 1
    let start = time.monotonic()
    let mutable result = ARCHMISC_WASM_WAIT_TIMED_OUT
    let mutable done = false
    while not done {
        if timeout_ns >= 0 then {
            let elapsed = time.since(start).nanoseconds
            let remaining = timeout_ns - elapsed
            if remaining <= 0 then {
                done = true
                break
            }
            when threadx.condvar_wait_timeout(slot.cond, slot.mutex, time.nanoseconds(remaining)) is {
                Result.error(problem: e) => {
                    done = true
                    break
                }
                Result.ok(value: woken) => { }
            }
        } else {
            when threadx.condvar_wait(slot.cond, slot.mutex) is {
                Result.error(problem: e) => {
                    done = true
                    break
                }
                Result.ok(value: _) => { }
            }
        }
        if slot.generation[0] != generation or slot.wake_budget > 0 then {
            if slot.wake_budget > 0 then {
                slot.wake_budget = slot.wake_budget - 1
                result = ARCHMISC_WASM_WAIT_OK
                done = true
            } else if timeout_ns >= 0 then {
                let elapsed_after = time.since(start).nanoseconds
                if elapsed_after >= timeout_ns then {
                    done = true
                }
            }
        }
    }
    if slot.waiters > 0 then {
        slot.waiters = slot.waiters - 1
    }
    when sync.mutex_unlock(slot.mutex) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { }
    }
    return result
}

function archmisc_memory_atomic_wait64(memory: ArchMemory, offset: integer, expected: integer, timeout_ns: integer) -> integer {
    let current = archmisc_memory_load64(memory, offset)
    if current != expected then {
        return ARCHMISC_WASM_WAIT_NOT_EQUAL
    }
    return archmisc_memory_atomic_wait32(memory, offset, archmisc_memory_load32(memory, offset), timeout_ns)
}

// memory.atomic.notify: wakes up to `count` waiters parked on `offset`,
// returns the number of waiters actually notified (0 when none are parked).
function archmisc_memory_atomic_notify(memory: ArchMemory, offset: integer, count: integer) -> integer {
    if count <= 0 then {
        return 0
    }
    if not archmisc_wait_slot_exists(offset) then {
        return 0
    }
    let mutable slot = archmisc_wait_slot(offset)
    when sync.mutex_lock(slot.mutex) is {
        Result.error(problem: e) => { return 0 }
        Result.ok(value: _) => { }
    }
    let parked = slot.waiters
    let mutable woke = parked
    if woke > count then {
        woke = count
    }
    slot.wake_budget = woke
    slot.generation[0] = slot.generation[0] + 1
    let mutable k = 0
    while k < woke {
        threadx.condvar_notify_one(slot.cond)
        k += 1
    }
    when sync.mutex_unlock(slot.mutex) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { }
    }
    return woke
}

// ---- feature detection ----------------------------------------------------

// Reports whether the running host supports a given CPU feature.  The X
// runtime does not expose CPUID-style detection to library code; these
// helpers report the features guaranteed by the X platform layer:
//   little_endian / big_endian from os.platform().endian;
//   atomics (64-bit and boolean atomics) are always available via sync.
function archmisc_host_endian() -> string {
    let p = os.platform()
    return p.endian
}

function archmisc_host_is_little_endian() -> boolean {
    return archmisc_host_endian() == "little"
}

function archmisc_host_is_big_endian() -> boolean {
    return archmisc_host_endian() == "big"
}

function archmisc_host_pointer_bits() -> integer {
    return os.platform().pointer_bits
}

function archmisc_host_architecture() -> string {
    return os.platform().architecture
}

// X atomic operations exist on every supported host.
function archmisc_has_atomics() -> boolean {
    return true
}

// Aligned vector width available through arch.x software vector helpers:
// 128-bit vectors are modelled as lane lists, always available.
function archmisc_has_vector_128() -> boolean {
    return true
}

// ---- target family predicates ---------------------------------------------

function archmisc_target_is_wasi(family: string) -> boolean {
    return family == "wasm" or family == "wasm32" or family == "wasm64"
}

function archmisc_target_is_gpu(family: string) -> boolean {
    return family == "amdgpu" or family == "nvptx"
}

function archmisc_target_lane_bits(family: string) -> integer {
    if family == "s390x" or family == "powerpc64" or family == "powerpc" then {
        return 128
    }
    if family == "wasm32" or family == "wasm" then {
        return 128
    }
    if family == "amdgpu" then {
        return 64
    }
    if family == "nvptx" then {
        return 32
    }
    return 64
}

// Tuple of (name, pointer_bits, endian) for the running host.
function archmisc_host_summary() -> (string, integer, string) {
    let p = os.platform()
    return (p.name, p.pointer_bits, p.endian)
}

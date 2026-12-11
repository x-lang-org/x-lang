import memory

external "c" function aligned_alloc(alignment: integer, size: integer) -> *()

function libx_rc_allocate_aligned(size: integer) -> *() {
    return aligned_alloc(16, size)
}

function libx_rc_free_aligned(pointer: *()) -> unit {
    free(pointer)
}

external "c" function sched_yield() -> c_int

let mutable rc_registry_next: c_int
let mutable rc_registry_owner: c_int
let mutable rc_debug_next: c_int
let mutable rc_debug_owner: c_int

// Separate ticket locks preserve registry/debug lock ordering without relying
// on a particular libc's pthread_mutex_t storage layout.
function libx_rc_acquire_ticket(next: *(), owner: *()) -> unit {
    let ticket = atomic_fetch_add_i32(next, 1 as c_int) as integer
    let mut spins = 0
    while (atomic_load_i32(owner) as integer) != ticket {
        spins = spins + 1
        if spins == 64 {
            sched_yield()
            spins = 0
        }
    }
}

function x_libx_rc_lock() -> unit {
    libx_rc_acquire_ticket(address_of(rc_registry_next), address_of(rc_registry_owner))
}

function x_libx_rc_unlock() -> unit {
    atomic_fetch_add_i32(address_of(rc_registry_owner), 1 as c_int)
}

export function x_libx_rc_debug_lock() -> unit {
    libx_rc_acquire_ticket(address_of(rc_debug_next), address_of(rc_debug_owner))
}

export function x_libx_rc_debug_unlock() -> unit {
    atomic_fetch_add_i32(address_of(rc_debug_owner), 1 as c_int)
}

external "c" function write(fd: c_int, data: *(), size: integer) -> integer

function libx_rc_stderr(data: *(), size: integer) -> unit {
    write(2 as c_int, data, size)
}

let mutable libx_arena_next: c_int
let mutable libx_arena_owner: c_int

function libx_arena_lock() -> unit {
    libx_rc_acquire_ticket(address_of(libx_arena_next), address_of(libx_arena_owner))
}

function libx_arena_unlock() -> unit {
    atomic_fetch_add_i32(address_of(libx_arena_owner), 1 as c_int)
}

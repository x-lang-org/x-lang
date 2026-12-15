// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Implementation of (safe) user arenas.
//
// This file contains the implementation of user arenas wherein Go values can
// be manually allocated and freed in bulk. The act of manually freeing memory,
// potentially before a GC cycle, means that a garbage collection cycle can be
// delayed, improving efficiency by reducing GC cycle frequency. There are other
// potential efficiency benefits, such as improved locality and access to a more
// efficient allocation strategy.
//
// What makes the arenas here safe is that once they are freed, accessing the
// arena's memory will cause an explicit program fault, and the arena's address
// space will not be reused until no more pointers into it are found. There's one
// exception to this: if an arena allocated memory that isn't exhausted, it's placed
// back into a pool for reuse. This means that a crash is not always guaranteed.
//
// While this may seem unsafe, it still prevents memory corruption, and is in fact
// necessary in order to make new(T) a valid implementation of arenas. Such a property
// is desirable to allow for a trivial implementation. (It also avoids complexities
// that arise from synchronization with the GC when trying to set the arena chunks to
// fault while the GC is active.)
//
// The implementation works in layers. At the bottom, arenas are managed in chunks.
// Each chunk must be a multiple of the heap arena size, or the heap arena size must
// be divisible by the arena chunks. The address space for each chunk, and each
// corresponding heapArena for that address space, are eternally reserved for use as
// arena chunks. That is, they can never be used for the general heap. Each chunk
// is also represented by a single mspan, and is modeled as a single large heap
// allocation. It must be, because each chunk contains ordinary Go values that may
// point into the heap, so it must be scanned just like any other object. Any
// pointer into a chunk will therefore always cause the whole chunk to be scanned
// while its corresponding arena is still live.
//
// Chunks may be allocated either from new memory mapped by the OS on our behalf,
// or by reusing old freed chunks. When chunks are freed, their underlying memory
// is returned to the OS, set to fault on access, and may not be reused until the
// program doesn't point into the chunk anymore (the code refers to this state as
// "quarantined"), a property checked by the GC.
//
// The sweeper handles moving chunks out of this quarantine state to be ready for
// reuse. When the chunk is placed into the quarantine state, its corresponding
// span is marked as noscan so that the GC doesn't try to scan memory that would
// cause a fault.
//
// At the next layer are the user arenas themselves. They consist of a single
// active chunk which new Go values are bump-allocated into and a list of chunks
// that were exhausted when allocating into the arena. Once the arena is freed,
// it frees all full chunks it references, and places the active one onto a reuse
// list for a future arena to use. Each arena keeps its list of referenced chunks
// explicitly live until it is freed. Each user arena also maps to an object which
// has a finalizer attached that ensures the arena's chunks are all freed even if
// the arena itself is never explicitly freed.
//
// Pointer-ful memory is bump-allocated from low addresses to high addresses in each
// chunk, while pointer-free memory is bump-allocated from high address to low
// addresses. The reason for this is to take advantage of a GC optimization wherein
// the GC will stop scanning an object when there are no more pointers in it, which
// also allows us to elide clearing the heap bitmap for pointer-free Go values
// allocated into arenas.
//
// Note that arenas are not safe to use concurrently.
//
// In summary, there are 2 resources: arenas, and arena chunks. They exist in the
// following lifecycle:
//
// (1) A new arena is created via newArena.
// (2) Chunks are allocated to hold memory allocated into the arena with new or slice.
//    (a) Chunks are first allocated from the reuse list of partially-used chunks.
//    (b) If there are no such chunks, then chunks on the ready list are taken.
//    (c) Failing all the above, memory for a new chunk is mapped.
// (3) The arena is freed, or all references to it are dropped, triggering its finalizer.
//    (a) If the GC is not active, exhausted chunks are set to fault and placed on a
//        quarantine list.
//    (b) If the GC is active, exhausted chunks are placed on a fault list and will
//        go through step (a) at a later point in time.
//    (c) Any remaining partially-used chunk is placed on a reuse list.
// (4) Once no more pointers are found into quarantined arena chunks, the sweeper
//     takes these chunks out of quarantine and places them on the ready list.

// X 0.0.1 — src/runtime/arena.x
module runtime

import internal.abi
import internal.goarch
import internal.runtime.atomic
import internal.runtime.math
import internal.runtime.sys
import unsafe

// arena_new_arena is a wrapper around newUserArena.
//x:linkname arena_new_arena arena.runtime_arena_newArena
function arena_new_arena() -> unsafe::Pointer {
    return new_user_arena_inner() as unsafe::Pointer
}

// arena_arena_new is a wrapper around (*userArena).new, except that typ
// is an any (must be a *_type, still) and typ must be a type descriptor
// for a pointer to the type to actually be allocated, i.e. pass a *T
// to allocate a T. This is necessary because this function returns a *T.
//x:linkname arena_arena_new arena.runtime_arena_arena_New
function arena_arena_new(arena: unsafe::Pointer, mutable typ: any) -> any {
    let mutable t = eface_of(&typ).data as &Type
    if t.kind() != abi::POINTER {
        throw("arena_New: non-pointer type")
    }
    let te = (t as unsafe::Pointer as &Ptrtype).elem
    let x = (arena as &UserArena_inner).new(te)
    let mutable result: any = nil
    let mutable e = eface_of(&result)
    e.type = t
    e.data = x
    return result
}

// arena_arena_slice is a wrapper around (*userArena).slice.
//x:linkname arena_arena_slice arena.runtime_arena_arena_Slice
function arena_arena_slice(arena: unsafe::Pointer, slice: any, cap: integer) {
    (arena as &UserArena_inner).slice(slice, cap)
}

// arena_arena_free is a wrapper around (*userArena).free.
//x:linkname arena_arena_free arena.runtime_arena_arena_Free
function arena_arena_free(arena: unsafe::Pointer) {
    (arena as &UserArena_inner).free()
}

// arena_heapify takes a value that lives in an arena and makes a copy
// of it on the heap. Values that don't live in an arena are returned unmodified.
//x:linkname arena_heapify arena.runtime_arena_heapify
function arena_heapify(mutable s: any) -> any {
    let mutable v: unsafe::Pointer = nil
    let e = eface_of(&s)
    let mutable t = e.type
    when t.kind() is {
        abi::STRING => {
            v = string_struct_of(e.data as &string).str
        }
        abi::SLICE => {
            v = (e.data as &Slice).array
        }
        abi::POINTER => {
            v = e.data
        }
        _ => {
            panic("arena: Clone only supports pointers, slices, and strings")
        }
    }
    let span = span_of(v as uintptr)
    if span == nil or not span.is_user_arena_chunk {
        return s
    }
    let mutable x: any = nil
    when t.kind() is {
        abi::STRING => {
            let s1 = assert_as<string>(s)
            let (s2, b) = rawstring(s1.length())
            b.copy_from(s1)
            x = s2
        }
        abi::SLICE => {
            let len = (e.data as &Slice).len
            let et = (t as unsafe::Pointer as &Slicetype).elem
            let mutable sl = &Slice {}
            *sl = Slice { array: makeslicecopy(et, len, len, (e.data as &Slice).array), len: len, cap: len }
            let mutable xe = eface_of(&x)
            xe.type = t
            xe.data = sl as unsafe::Pointer
        }
        abi::POINTER => {
            let et = (t as unsafe::Pointer as &Ptrtype).elem
            let e2 = newobject(et)
            typedmemmove(et, e2, e.data)
            let mutable xe = eface_of(&x)
            xe.type = t
            xe.data = e2
        }
    }
    return x
}

// userArenaChunkBytes is the size of a user arena chunk.
const USER_ARENA_CHUNK_BYTES_MAX = 8 << 20

const USER_ARENA_CHUNK_BYTES_inner = ((((USER_ARENA_CHUNK_BYTES_MAX - HEAP_ARENA_BYTES) as int64) & (((USER_ARENA_CHUNK_BYTES_MAX - HEAP_ARENA_BYTES) as int64) >> 63)) + HEAP_ARENA_BYTES) as uintptr

// USER_ARENA_CHUNK_PAGES is the number of pages a user arena chunk uses.
const USER_ARENA_CHUNK_PAGES = USER_ARENA_CHUNK_BYTES_inner / PAGE_SIZE_inner_2

// USER_ARENA_CHUNK_MAX_ALLOC_BYTES is the maximum size of an object that can
// be allocated from an arena. This number is chosen to cap worst-case
// fragmentation of user arenas to 25%. Larger allocations are redirected
// to the heap.
const USER_ARENA_CHUNK_MAX_ALLOC_BYTES = USER_ARENA_CHUNK_BYTES_inner / 4

function init() {
    if USER_ARENA_CHUNK_PAGES * PAGE_SIZE_inner_2 != USER_ARENA_CHUNK_BYTES_inner {
        throw("user arena chunk size is not a multiple of the page size")
    }
    if USER_ARENA_CHUNK_BYTES_inner % phys_page_size_inner != 0 {
        throw("user arena chunk size is not a multiple of the physical page size")
    }
    if USER_ARENA_CHUNK_BYTES_inner < HEAP_ARENA_BYTES {
        if HEAP_ARENA_BYTES % USER_ARENA_CHUNK_BYTES_inner != 0 {
            throw("user arena chunk size is smaller than a heap arena, but doesn't divide it")
        }
    } else {
        if USER_ARENA_CHUNK_BYTES_inner % HEAP_ARENA_BYTES != 0 {
            throw("user arena chunks size is larger than a heap arena, but not a multiple")
        }
    }
    lock_init(&user_arena_state.lock, LOCK_RANK_USER_ARENA_STATE)
}

//x:linkname user_arena_chunk_reserve_bytes runtime.userArenaChunkReserveBytes
// user_arena_chunk_reserve_bytes returns the amount of additional bytes to reserve for
// heap metadata.
function user_arena_chunk_reserve_bytes() -> uintptr {
    return USER_ARENA_CHUNK_BYTES_inner / goarch::PTR_SIZE / 8 + unsafe::sizeof(Type {})
}

struct UserArena_inner {
    full_list: &Mspan,
    active: &Mspan,
    refs: [unsafe::Pointer],
    defunct: atomic::Bool,
}

//x:linkname new_user_arena_inner runtime.newUserArena
// new_user_arena_inner creates a new userArena ready to be used.
function new_user_arena_inner() -> &UserArena_inner {
    let mutable a = &UserArena_inner {}
    set_finalizer(a, function(mutable a: &UserArena_inner) {
        a.free()
    })
    a.refill()
    return a
}

// UserArena.new allocates a new object of the provided type into the arena, and returns
// its pointer.
// This operation is not safe to call concurrently with other operations on the
// same arena.
function (mutable a: &UserArena_inner).new(typ: &Type) -> unsafe::Pointer {
    return a.alloc(typ, -1)
}

// UserArena.slice allocates a new slice backing store. slice must be a pointer to a slice
// (i.e. *[]T), because userArenaSlice will update the slice directly.
// cap determines the capacity of the slice backing store and must be non-negative.
// This operation is not safe to call concurrently with other operations on the
// same arena.
function (mutable a: &UserArena_inner).slice(mutable sl: any, cap: integer) {
    if cap < 0 {
        panic("userArena.slice: negative cap")
    }
    let i = eface_of(&sl)
    let mutable typ = i.type
    if typ.kind() != abi::POINTER {
        panic("slice result of non-ptr type")
    }
    typ = (typ as unsafe::Pointer as &Ptrtype).elem
    if typ.kind() != abi::SLICE {
        panic("slice of non-ptr-to-slice type")
    }
    typ = (typ as unsafe::Pointer as &Slicetype).elem
    *(i.data as &Slice) = Slice { array: a.alloc(typ, cap), len: cap, cap: cap }
}

// UserArena.free returns the userArena's chunks back to mheap and marks it as defunct.
// Must be called at most once for any given arena.
// This operation is not safe to call concurrently with other operations on the
// same arena.
function (mutable a: &UserArena_inner).free() {
    if a.defunct.load() {
        panic("arena double free")
    }
    a.defunct.store(true)
    set_finalizer(a, nil)
    let mutable s = a.full_list
    let mutable i = a.refs.length() - 2
    while s != nil {
        a.full_list = s.next
        s.next = nil
        free_user_arena_chunk(s, a.refs[i])
        s = a.full_list
        i -= 1
    }
    if a.full_list != nil or i >= 0 {
        throw("full list doesn't match refs list in length")
    }
    s = a.active
    if s != nil {
        if RACEENABLED_inner or MSANENABLED or ASANENABLED {
            free_user_arena_chunk(s, a.refs[a.refs.length() - 1])
        } else {
            lock_inner(&user_arena_state.lock)
            user_arena_state.reuse = user_arena_state.reuse.appending(LiveUserArenaChunk { mspan: s, x: a.refs[a.refs.length() - 1] })
            unlock_inner(&user_arena_state.lock)
        }
    }
    a.active = nil
    a.refs = nil
}

// UserArena.alloc reserves space in the current chunk or calls refill and reserves space
// in a new chunk. If cap is negative, the type will be taken literally, otherwise
// it will be considered as an element type for a slice backing store with capacity
// cap.
function (mutable a: &UserArena_inner).alloc(typ: &Type, cap: integer) -> unsafe::Pointer {
    let mutable s = a.active
    let mutable x: unsafe::Pointer = nil
    loop {
        x = s.user_arena_next_free(typ, cap)
        if x != nil {
            break
        }
        s = a.refill()
    }
    return x
}

// UserArena.refill inserts the current arena chunk onto the full list and obtains a new
// one, either from the partial list or allocating a new one, both from mheap.
function (mutable a: &UserArena_inner).refill() -> &Mspan {
    let mutable s = a.active
    if s != nil {
        if s.user_arena_chunk_free.size() > USER_ARENA_CHUNK_MAX_ALLOC_BYTES {
            throw("wasted too much memory in an arena chunk")
        }
        s.next = a.full_list
        a.full_list = s
        a.active = nil
        s = nil
    }
    let mutable x: unsafe::Pointer = nil
    lock_inner(&user_arena_state.lock)
    if user_arena_state.reuse.length() > 0 {
        let n = user_arena_state.reuse.length() - 1
        x = user_arena_state.reuse[n].x
        s = user_arena_state.reuse[n].mspan
        user_arena_state.reuse[n].x = nil
        user_arena_state.reuse[n].mspan = nil
        user_arena_state.reuse = user_arena_state.reuse[..<n]
    }
    unlock_inner(&user_arena_state.lock)
    if s == nil {
        (x, s) = new_user_arena_chunk()
        if s == nil {
            throw("out of memory")
        }
    }
    a.refs = a.refs.appending(x)
    a.active = s
    return s
}

struct LiveUserArenaChunk {
    mspan: &Mspan,
    x: unsafe::Pointer,
}

function (self_recv: LiveUserArenaChunk).alloc_bits_for_index(alloc_bit_index: uintptr) -> MarkBits {
    return self_recv.mspan.alloc_bits_for_index(alloc_bit_index)
}

function (self_recv: LiveUserArenaChunk).base() -> uintptr {
    return self_recv.mspan.base()
}

function (self_recv: LiveUserArenaChunk).count_alloc() -> integer {
    return self_recv.mspan.count_alloc()
}

function (self_recv: LiveUserArenaChunk).dec_pin_counter(offset: uintptr) -> boolean {
    return self_recv.mspan.dec_pin_counter(offset)
}

function (self_recv: LiveUserArenaChunk).divide_by_elem_size(n: uintptr) -> uintptr {
    return self_recv.mspan.divide_by_elem_size(n)
}

function (self_recv: LiveUserArenaChunk).ensure_swept() {
    self_recv.mspan.ensure_swept()
}

function (self_recv: LiveUserArenaChunk).get_pinner_bits() -> &PinnerBits {
    return self_recv.mspan.get_pinner_bits()
}

function (self_recv: LiveUserArenaChunk).heap_bits() -> [uintptr] {
    return self_recv.mspan.heap_bits()
}

function (self_recv: LiveUserArenaChunk).heap_bits_small_for_addr(addr: uintptr) -> uintptr {
    return self_recv.mspan.heap_bits_small_for_addr(addr)
}

function (self_recv: LiveUserArenaChunk).in_list() -> boolean {
    return self_recv.mspan.in_list()
}

function (self_recv: LiveUserArenaChunk).inc_pin_counter(offset: uintptr) {
    self_recv.mspan.inc_pin_counter(offset)
}

function (self_recv: LiveUserArenaChunk).init(base: uintptr, npages: uintptr) {
    self_recv.mspan.init(base, npages)
}

function (self_recv: LiveUserArenaChunk).init_heap_bits() {
    self_recv.mspan.init_heap_bits()
}

function (self_recv: LiveUserArenaChunk).is_free(index: uintptr) -> boolean {
    return self_recv.mspan.is_free(index)
}

function (self_recv: LiveUserArenaChunk).is_free_or_newly_allocated(index: uintptr) -> boolean {
    return self_recv.mspan.is_free_or_newly_allocated(index)
}

function (self_recv: LiveUserArenaChunk).is_unused_user_arena_chunk() -> boolean {
    return self_recv.mspan.is_unused_user_arena_chunk()
}

function (self_recv: LiveUserArenaChunk).new_pinner_bits() -> &PinnerBits {
    return self_recv.mspan.new_pinner_bits()
}

function (self_recv: LiveUserArenaChunk).next_free_index() -> uint16 {
    return self_recv.mspan.next_free_index()
}

function (self_recv: LiveUserArenaChunk).obj_base(addr: uintptr) -> uintptr {
    return self_recv.mspan.obj_base(addr)
}

function (self_recv: LiveUserArenaChunk).obj_index(p: uintptr) -> uintptr {
    return self_recv.mspan.obj_index(p)
}

function (self_recv: LiveUserArenaChunk).pinner_bit_size() -> uintptr {
    return self_recv.mspan.pinner_bit_size()
}

function (self_recv: LiveUserArenaChunk).refill_alloc_cache(which_byte: uint16) {
    self_recv.mspan.refill_alloc_cache(which_byte)
}

function (self_recv: LiveUserArenaChunk).refresh_pinner_bits() {
    self_recv.mspan.refresh_pinner_bits()
}

function (self_recv: LiveUserArenaChunk).report_zombies() {
    self_recv.mspan.report_zombies()
}

function (self_recv: LiveUserArenaChunk).set_pinner_bits(p: &PinnerBits) {
    self_recv.mspan.set_pinner_bits(p)
}

function (self_recv: LiveUserArenaChunk).set_user_arena_chunk_to_fault() {
    self_recv.mspan.set_user_arena_chunk_to_fault()
}

function (self_recv: LiveUserArenaChunk).special_find_splice_point(offset: uintptr, kind: byte) -> (&&Special, boolean) {
    return self_recv.mspan.special_find_splice_point(offset, kind)
}

function (self_recv: LiveUserArenaChunk).type_pointers_of(addr: uintptr, size: uintptr) -> TypePointers {
    return self_recv.mspan.type_pointers_of(addr, size)
}

function (self_recv: LiveUserArenaChunk).type_pointers_of_type(typ: &abi::Type, addr: uintptr) -> TypePointers {
    return self_recv.mspan.type_pointers_of_type(typ, addr)
}

function (self_recv: LiveUserArenaChunk).type_pointers_of_unchecked(addr: uintptr) -> TypePointers {
    return self_recv.mspan.type_pointers_of_unchecked(addr)
}

function (self_recv: LiveUserArenaChunk).user_arena_next_free(typ: &Type, cap: integer) -> unsafe::Pointer {
    return self_recv.mspan.user_arena_next_free(typ, cap)
}

function (self_recv: LiveUserArenaChunk).write_heap_bits_small(x: uintptr, data_size: uintptr, typ: &Type) -> uintptr {
    return self_recv.mspan.write_heap_bits_small(x, data_size, typ)
}

function (self_recv: LiveUserArenaChunk).write_user_arena_heap_bits(addr: uintptr) -> WriteUserArenaHeapBits {
    return self_recv.mspan.write_user_arena_heap_bits(addr)
}

//x:linkname user_arena_state runtime.userArenaState
let mutable user_arena_state: struct { lock: Mutex_inner, reuse: [LiveUserArenaChunk], fault: [LiveUserArenaChunk] }

// Mspan.user_arena_next_free reserves space in the user arena for an item of the specified
// type. If cap is not -1, this is for an array of cap elements of type t.
function (mutable s: &Mspan).user_arena_next_free(mutable typ: &Type, cap: integer) -> unsafe::Pointer {
    let mutable size = typ.size_
    if cap > 0 {
        if size > ~(0 as uintptr) / (cap as uintptr) {
            throw("out of memory")
        }
        size *= cap as uintptr
    }
    if size == 0 or cap == 0 {
        return (&zerobase) as unsafe::Pointer
    }
    if size > USER_ARENA_CHUNK_MAX_ALLOC_BYTES {
        if cap >= 0 {
            return newarray(typ, cap)
        }
        return newobject(typ)
    }
    let mutable mp = acquirem_inner()
    if mp.mallocing != 0 {
        throw("malloc deadlock")
    }
    if mp.gsignal == getg_inner() {
        throw("malloc during signal")
    }
    mp.mallocing = 1
    let mutable ptr: unsafe::Pointer = nil
    if not typ.pointers() {
        let (v, ok) = s.user_arena_chunk_free.take_from_back(size, typ.align_)
        if ok {
            ptr = v as unsafe::Pointer
        }
    } else {
        let (v, ok) = s.user_arena_chunk_free.take_from_front(size, typ.align_)
        if ok {
            ptr = v as unsafe::Pointer
        }
    }
    if ptr == nil {
        mp.mallocing = 0
        releasem_inner(mp)
        return nil
    }
    if s.needzero != 0 {
        throw("arena chunk needs zeroing, but should already be zeroed")
    }
    if typ.pointers() {
        if cap >= 0 {
            user_arena_heap_bits_set_slice_type(typ, cap, ptr, s)
        } else {
            user_arena_heap_bits_set_type(typ, ptr, s)
        }
        let mutable c = get_m_cache(mp)
        if c == nil {
            throw("mallocgc called without a P or outside bootstrapping")
        }
        if cap > 0 {
            c.scan_alloc += size - (typ.size_ - typ.ptr_bytes)
        } else {
            c.scan_alloc += typ.ptr_bytes
        }
    }
    publication_barrier()
    mp.mallocing = 0
    releasem_inner(mp)
    return ptr
}

//x:linkname user_arena_heap_bits_set_slice_type runtime.userArenaHeapBitsSetSliceType
// user_arena_heap_bits_set_slice_type is the equivalent of heapBitsSetType but for
// Go slice backing store values allocated in a user arena chunk. It sets up the
// heap bitmap for n consecutive values with type typ allocated at address ptr.
function user_arena_heap_bits_set_slice_type(typ: &Type, n: integer, ptr: unsafe::Pointer, s: &Mspan) {
    let (mem, overflow) = math::mul_uintptr(typ.size_, n as uintptr)
    if overflow or n < 0 or mem > MAX_ALLOC {
        panic("runtime: allocation size out of range" as PlainError)
    }
    {
        let mutable i = 0
        while i < n {
            user_arena_heap_bits_set_type(typ, add(ptr, (i as uintptr) * typ.size_), s)
            i += 1
        }
    }
}

//x:linkname user_arena_heap_bits_set_type runtime.userArenaHeapBitsSetType
// user_arena_heap_bits_set_type is the equivalent of heapSetType but for
// non-slice-backing-store Go values allocated in a user arena chunk. It
// sets up the type metadata for the value with type typ allocated at address ptr.
// base is the base address of the arena chunk.
function user_arena_heap_bits_set_type(typ: &Type, ptr: unsafe::Pointer, mutable s: &Mspan) {
    let base = s.base()
    let mutable h = s.write_user_arena_heap_bits(ptr as uintptr)
    let p = get_gc_mask(typ)
    let nb = typ.ptr_bytes / goarch::PTR_SIZE
    {
        let mutable i = 0 as uintptr
        while i < nb {
            let mutable k = nb - i
            if k > PTR_BITS {
                k = PTR_BITS
            }
            h = h.write(s, read_uintptr(addb(p, i / 8)), k)
            i += PTR_BITS
        }
    }
    h = h.pad(s, typ.size_ - typ.ptr_bytes)
    h.flush(s, ptr as uintptr, typ.size_)
    s.large_type.ptr_bytes = (ptr as uintptr) - base + typ.ptr_bytes
    // Double-check that the bitmap was written out correctly.
    const DOUBLE_CHECK = false
    if DOUBLE_CHECK {
        double_check_heap_pointers_interior(ptr as uintptr, ptr as uintptr, typ.size_, typ.size_, typ, &s.large_type, s)
    }
}

struct WriteUserArenaHeapBits {
    offset: uintptr,
    mask: uintptr,
    valid: uintptr,
    low: uintptr,
}

function (mutable s: &Mspan).write_user_arena_heap_bits(addr: uintptr) -> WriteUserArenaHeapBits {
    let mutable h = WriteUserArenaHeapBits {}
    let offset = addr - s.base()
    h.low = offset / goarch::PTR_SIZE % PTR_BITS
    h.offset = offset - h.low * goarch::PTR_SIZE
    h.mask = 0
    h.valid = h.low
    return h
}

// WriteUserArenaHeapBits.write appends the pointerness of the next valid pointer slots
// using the low valid bits of bits. 1=pointer, 0=scalar.
function (mutable h: WriteUserArenaHeapBits).write(mutable s: &Mspan, bits: uintptr, valid: uintptr) -> WriteUserArenaHeapBits {
    if h.valid + valid <= PTR_BITS {
        h.mask |= bits << h.valid
        h.valid += valid
        return h
    }
    let data = h.mask | (bits << h.valid)
    h.mask = bits >> (PTR_BITS - h.valid)
    h.valid += valid - PTR_BITS
    let idx = h.offset / (PTR_BITS * goarch::PTR_SIZE)
    let m = ((1 as uintptr) << h.low) - 1
    let mutable bitmap = s.heap_bits()
    bitmap[idx] = bswap_if_big_endian((bswap_if_big_endian(bitmap[idx]) & m) | data)
    h.offset += PTR_BITS * goarch::PTR_SIZE
    h.low = 0
    return h
}

// Add padding of size bytes.
function (mutable h: WriteUserArenaHeapBits).pad(s: &Mspan, size: uintptr) -> WriteUserArenaHeapBits {
    if size == 0 {
        return h
    }
    let mutable words = size / goarch::PTR_SIZE
    while words > PTR_BITS {
        h = h.write(s, 0, PTR_BITS)
        words -= PTR_BITS
    }
    return h.write(s, 0, words)
}

// Flush the bits that have been written, and add zeros as needed
// to cover the full object [addr, addr+size).
function (mutable h: WriteUserArenaHeapBits).flush(mutable s: &Mspan, addr: uintptr, size: uintptr) {
    let offset = addr - s.base()
    let mutable zeros = (offset + size - h.offset) / goarch::PTR_SIZE - h.valid
    if zeros > 0 {
        let mutable z = PTR_BITS - h.valid
        if z > zeros {
            z = zeros
        }
        h.valid += z
        zeros -= z
    }
    let mutable bitmap = s.heap_bits()
    let idx = h.offset / (PTR_BITS * goarch::PTR_SIZE)
    if h.valid != h.low {
        let mutable m = ((1 as uintptr) << h.low) - 1
        m |= ~(((1 as uintptr) << h.valid) - 1)
        bitmap[idx] = bswap_if_big_endian((bswap_if_big_endian(bitmap[idx]) & m) | h.mask)
    }
    if zeros == 0 {
        return
    }
    h.offset += PTR_BITS * goarch::PTR_SIZE
    loop {
        let idx = h.offset / (PTR_BITS * goarch::PTR_SIZE)
        if zeros < PTR_BITS {
            bitmap[idx] = bswap_if_big_endian(bswap_if_big_endian(bitmap[idx]) & ~(((1 as uintptr) << zeros) - 1))
            break
        } else if zeros == PTR_BITS {
            bitmap[idx] = 0
            break
        } else {
            bitmap[idx] = 0
            zeros -= PTR_BITS
        }
        h.offset += PTR_BITS * goarch::PTR_SIZE
    }
}

//x:linkname bswap_if_big_endian runtime.bswapIfBigEndian
// bswap_if_big_endian swaps the byte order of the uintptr on goarch.BigEndian platforms,
// and leaves it alone elsewhere.
function bswap_if_big_endian(x: uintptr) -> uintptr {
    if goarch::BIG_ENDIAN {
        if goarch::PTR_SIZE == 8 {
            return sys::bswap64(x as uint64) as uintptr
        }
        return sys::bswap32(x as uint32) as uintptr
    }
    return x
}

//x:linkname new_user_arena_chunk runtime.newUserArenaChunk
// new_user_arena_chunk allocates a user arena chunk, which maps to a single
// heap arena and single span. Returns a pointer to the base of the chunk
// (this is really important: we need to keep the chunk alive) and the span.
function new_user_arena_chunk() -> (unsafe::Pointer, &Mspan) {
    if gcphase == G_CMARKTERMINATION {
        throw("newUserArenaChunk called with gcphase == _GCmarktermination")
    }
    if gc_blacken_enabled != 0 {
        deduct_assist_credit(USER_ARENA_CHUNK_BYTES_inner)
    }
    let mutable mp = acquirem_inner()
    if mp.mallocing != 0 {
        throw("malloc deadlock")
    }
    if mp.gsignal == getg_inner() {
        throw("malloc during signal")
    }
    mp.mallocing = 1
    let mutable span: &Mspan = nil
    systemstack(function() {
        span = mheap_.alloc_user_arena_chunk()
    })
    if span == nil {
        throw("out of memory")
    }
    let x = span.base() as unsafe::Pointer
    if gcphase != G_COFF {
        gcmarknewobject(span, span.base())
    }
    if RACEENABLED_inner {
        racemalloc(span.base() as unsafe::Pointer, span.elemsize)
    }
    if MSANENABLED {
        msanmalloc(span.base() as unsafe::Pointer, span.elemsize)
    }
    if ASANENABLED {
        let rz_start = span.base() + span.elemsize
        asanpoison(rz_start as unsafe::Pointer, span.limit - rz_start)
        asanunpoison(span.base() as unsafe::Pointer, span.elemsize)
    }
    {
        let rate = mem_profile_rate
        if rate > 0 {
            let mutable c = get_m_cache(mp)
            if c == nil {
                throw("newUserArenaChunk called without a P or outside bootstrapping")
            }
            if rate != 1 and USER_ARENA_CHUNK_BYTES_inner as int64 < c.next_sample {
                c.next_sample -= USER_ARENA_CHUNK_BYTES_inner as int64
            } else {
                profilealloc(mp, span.base() as unsafe::Pointer, USER_ARENA_CHUNK_BYTES_inner)
            }
        }
    }
    mp.mallocing = 0
    releasem_inner(mp)
    {
        let t = GcTrigger { kind: GC_TRIGGER_HEAP }
        if t.test() {
            gc_start(t)
        }
    }
    if debug.malloc {
        if inittrace.active and inittrace.id == getg_inner().goid {
            inittrace.bytes += USER_ARENA_CHUNK_BYTES_inner as uint64
        }
    }
    if (x as uintptr) % phys_page_size_inner != 0 {
        throw("user arena chunk is not aligned to the physical page size")
    }
    return (x, span)
}

// Mspan.is_unused_user_arena_chunk indicates that the arena chunk has been set to fault
// and doesn't contain any scannable memory anymore. However, it might still be
// mSpanInUse as it sits on the quarantine list, since it needs to be swept.
// This is not safe to execute unless the caller has ownership of the mspan or
// the world is stopped (preemption is prevented while the relevant state changes).
// This is really only meant to be used by accounting tests in the runtime to
// distinguish when a span shouldn't be counted (since mSpanInUse might not be
// enough).
function (s: &Mspan).is_unused_user_arena_chunk() -> boolean {
    return s.is_user_arena_chunk and s.spanclass == make_span_class(0, true)
}

// Mspan.set_user_arena_chunk_to_fault sets the address space for the user arena chunk to fault
// and releases any underlying memory resources.
// Must be in a non-preemptible state to ensure the consistency of statistics
// exported to MemStats.
function (mutable s: &Mspan).set_user_arena_chunk_to_fault() {
    if not s.is_user_arena_chunk {
        throw("invalid span in heapArena for user arena")
    }
    if s.npages * PAGE_SIZE_inner_2 != USER_ARENA_CHUNK_BYTES_inner {
        throw("span on userArena.faultList has invalid size")
    }
    s.spanclass = make_span_class(0, true)
    sys_fault(s.base() as unsafe::Pointer, s.npages * PAGE_SIZE_inner_2)
    gc_controller.heap_in_use.add(-((s.npages * PAGE_SIZE_inner_2) as int64))
    gc_controller.total_free.add(s.elemsize as int64)
    let mutable stats = memstats.heap_stats.acquire()
    atomic::xaddint64(&stats.committed, -((s.npages * PAGE_SIZE_inner_2) as int64))
    atomic::xaddint64(&stats.in_heap, -((s.npages * PAGE_SIZE_inner_2) as int64))
    atomic::xadd64(&stats.large_free_count, 1)
    atomic::xadd64(&stats.large_free, s.elemsize as int64)
    memstats.heap_stats.release()
    gc_controller.update(-(s.elemsize as int64), 0)
    if RACEENABLED_inner {
        racefree(s.base() as unsafe::Pointer, s.elemsize)
    }
    systemstack(function() {
        lock_inner(&mheap_.lock)
        mheap_.user_arena.quarantine_list.insert(s)
        unlock_inner(&mheap_.lock)
    })
}

//x:linkname in_user_arena_chunk runtime.inUserArenaChunk
// in_user_arena_chunk returns true if p points to a user arena chunk.
function in_user_arena_chunk(p: uintptr) -> boolean {
    let s = span_of(p)
    if s == nil {
        return false
    }
    return s.is_user_arena_chunk
}

//x:linkname free_user_arena_chunk runtime.freeUserArenaChunk
// free_user_arena_chunk releases the user arena represented by s back to the runtime.
// x must be a live pointer within s.
// The runtime will set the user arena to fault once it's safe (the GC is no longer running)
// and then once the user arena is no longer referenced by the application, will allow it to
// be reused.
function free_user_arena_chunk(mutable s: &Mspan, x: unsafe::Pointer) {
    if not s.is_user_arena_chunk {
        throw("span is not for a user arena")
    }
    if s.npages * PAGE_SIZE_inner_2 != USER_ARENA_CHUNK_BYTES_inner {
        throw("invalid user arena span size")
    }
    if RACEENABLED_inner {
        racefree(s.base() as unsafe::Pointer, s.elemsize)
    }
    if MSANENABLED {
        msanfree(s.base() as unsafe::Pointer, s.elemsize)
    }
    if ASANENABLED {
        asanpoison(s.base() as unsafe::Pointer, s.elemsize)
    }
    if VALGRINDENABLED {
        valgrind_free(s.base() as unsafe::Pointer)
    }
    let mp = acquirem_inner()
    if gcphase == G_COFF {
        lock_inner(&user_arena_state.lock)
        let fault_list = user_arena_state.fault
        user_arena_state.fault = nil
        unlock_inner(&user_arena_state.lock)
        s.set_user_arena_chunk_to_fault()
        for lc in fault_list {
            lc.mspan.set_user_arena_chunk_to_fault()
        }
        keep_alive(x)
        keep_alive(fault_list)
    } else {
        lock_inner(&user_arena_state.lock)
        user_arena_state.fault = user_arena_state.fault.appending(LiveUserArenaChunk { mspan: s, x: x })
        unlock_inner(&user_arena_state.lock)
    }
    releasem_inner(mp)
}

// Mheap.alloc_user_arena_chunk attempts to reuse a free user arena chunk represented
// as a span.
// Must be in a non-preemptible state to ensure the consistency of statistics
// exported to MemStats.
// Acquires the heap lock. Must run on the system stack for that reason.
//x:systemstack
function (mutable h: &Mheap).alloc_user_arena_chunk() -> &Mspan {
    let mutable s: &Mspan = nil
    let mutable base: uintptr = 0
    lock_inner(&h.lock)
    if not h.user_arena.ready_list.is_empty() {
        s = h.user_arena.ready_list.first
        h.user_arena.ready_list.remove(s)
        base = s.base()
    } else {
        let mutable hint_list = &h.user_arena.arena_hints
        if RACEENABLED_inner {
            hint_list = &h.arena_hints
        }
        let (v, mutable size) = h.sys_alloc(USER_ARENA_CHUNK_BYTES_inner, hint_list, &mheap_.user_arena_arenas)
        if size % USER_ARENA_CHUNK_BYTES_inner != 0 {
            throw("sysAlloc size is not divisible by userArenaChunkBytes")
        }
        if size > USER_ARENA_CHUNK_BYTES_inner {
            {
                let mutable i = USER_ARENA_CHUNK_BYTES_inner
                while i < size {
                    let mutable s = h.alloc_m_span_locked()
                    s.init((v as uintptr) + i, USER_ARENA_CHUNK_PAGES)
                    h.user_arena.ready_list.insert_back(s)
                    i += USER_ARENA_CHUNK_BYTES_inner
                }
            }
            size = USER_ARENA_CHUNK_BYTES_inner
        }
        base = v as uintptr
        if base == 0 {
            unlock_inner(&h.lock)
            return nil
        }
        s = h.alloc_m_span_locked()
    }
    unlock_inner(&h.lock)
    sys_map(base as unsafe::Pointer, USER_ARENA_CHUNK_BYTES_inner, &gc_controller.heap_released, "user arena chunk")
    sys_used(base as unsafe::Pointer, USER_ARENA_CHUNK_BYTES_inner, USER_ARENA_CHUNK_BYTES_inner)
    let spc = make_span_class(0, false)
    h.init_span(s, SPAN_ALLOC_HEAP, spc, base, USER_ARENA_CHUNK_PAGES, USER_ARENA_CHUNK_BYTES_inner)
    s.is_user_arena_chunk = true
    s.elemsize -= user_arena_chunk_reserve_bytes()
    s.freeindex = 1
    s.alloc_count = 1
    s.limit = s.base() + s.elemsize
    if ASANENABLED {
        s.elemsize -= red_zone_size(s.elemsize)
    }
    gc_controller.heap_in_use.add(USER_ARENA_CHUNK_BYTES_inner as int64)
    gc_controller.heap_released.add(-(USER_ARENA_CHUNK_BYTES_inner as int64))
    let mutable stats = memstats.heap_stats.acquire()
    atomic::xaddint64(&stats.in_heap, USER_ARENA_CHUNK_BYTES_inner as int64)
    atomic::xaddint64(&stats.committed, USER_ARENA_CHUNK_BYTES_inner as int64)
    atomic::xadd64(&stats.large_alloc, s.elemsize as int64)
    atomic::xadd64(&stats.large_alloc_count, 1)
    memstats.heap_stats.release()
    gc_controller.total_alloc.add(s.elemsize as int64)
    gc_controller.update(s.elemsize as int64, 0)
    s.init_heap_bits()
    memclr_no_heap_pointers_inner(s.base() as unsafe::Pointer, s.elemsize)
    s.needzero = 0
    s.free_index_for_scan = 1
    s.user_arena_chunk_free = make_addr_range_inner(base, base + s.elemsize)
    h.central[spc].mcentral.full_swept(h.sweepgen).push(s)
    *((&s.large_type) as unsafe::Pointer as &uintptr) = s.limit as unsafe::Pointer as uintptr
    *((&s.large_type.gc_data) as unsafe::Pointer as &uintptr) = s.limit + unsafe::sizeof(Type {})
    s.large_type.ptr_bytes = 0
    s.large_type.size_ = s.elemsize
    return s
}

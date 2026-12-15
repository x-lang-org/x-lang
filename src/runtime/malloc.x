// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Memory allocator.
//
// This was originally based on tcmalloc, but has diverged quite a bit.
// http://goog-perftools.sourceforge.net/doc/tcmalloc.html
// The main allocator works in runs of pages.
// Small allocation sizes (up to and including 32 kB) are
// rounded to one of about 70 size classes, each of which
// has its own free set of objects of exactly that size.
// Any free page of memory can be split into a set of objects
// of one size class, which are then managed using a free bitmap.
//
// The allocator's data structures are:
//
//	fixalloc: a free-list allocator for fixed-size off-heap objects,
//		used to manage storage used by the allocator.
//	mheap: the malloc heap, managed at page (8192-byte) granularity.
//	mspan: a run of in-use pages managed by the mheap.
//	mcentral: collects all spans of a given size class.
//	mcache: a per-P cache of mspans with free space.
//	mstats: allocation statistics.
//
// Allocating a small object proceeds up a hierarchy of caches:
//
//	1. Round the size up to one of the small size classes
//	   and look in the corresponding mspan in this P's mcache.
//	   Scan the mspan's free bitmap to find a free slot.
//	   If there is a free slot, allocate it.
//	   This can all be done without acquiring a lock.
//
//	2. If the mspan has no free slots, obtain a new mspan
//	   from the mcentral's list of mspans of the required size
//	   class that have free space.
//	   Obtaining a whole span amortizes the cost of locking
//	   the mcentral.
//
//	3. If the mcentral's mspan list is empty, obtain a run
//	   of pages from the mheap to use for the mspan.
//
//	4. If the mheap is empty or has no page runs large enough,
//	   allocate a new group of pages (at least 1MB) from the
//	   operating system. Allocating a large run of pages
//	   amortizes the cost of talking to the operating system.
//
// Sweeping an mspan and freeing objects on it proceeds up a similar
// hierarchy:
//
//	1. If the mspan is being swept in response to allocation, it
//	   is returned to the mcache to satisfy the allocation.
//
//	2. Otherwise, if the mspan still has allocated objects in it,
//	   it is placed on the mcentral free list for the mspan's size
//	   class.
//
//	3. Otherwise, if all objects in the mspan are free, the mspan's
//	   pages are returned to the mheap and the mspan is now dead.
//
// Allocating and freeing a large object uses the mheap
// directly, bypassing the mcache and mcentral.
//
// If mspan.needzero is false, then free object slots in the mspan are
// already zeroed. Otherwise if needzero is true, objects are zeroed as
// they are allocated. There are various benefits to delaying zeroing
// this way:
//
//	1. Stack frame allocation can avoid zeroing altogether.
//
//	2. It exhibits better temporal locality, since the program is
//	   probably about to write to the memory.
//
//	3. We don't zero pages that never get reused.
// Virtual memory layout
//
// The heap consists of a set of arenas, which are 64MB on 64-bit and
// 4MB on 32-bit (heapArenaBytes). Each arena's start address is also
// aligned to the arena size.
//
// Each arena has an associated heapArena object that stores the
// metadata for that arena: the heap bitmap for all words in the arena
// and the span map for all pages in the arena. heapArena objects are
// themselves allocated off-heap.
//
// Since arenas are aligned, the address space can be viewed as a
// series of arena frames. The arena map (mheap_.arenas) maps from
// arena frame number to *heapArena, or nil for parts of the address
// space not backed by the Go heap. The arena map is structured as a
// two-level array consisting of a "L1" arena map and many "L2" arena
// maps; however, since arenas are large, on many architectures, the
// arena map consists of a single, large L2 map.
//
// The arena map covers the entire possible address space, allowing
// the Go heap to use any part of the address space. The allocator
// attempts to keep arenas contiguous so that large spans (and hence
// large objects) can cross arenas.

// X 0.0.1 — src/runtime/malloc.x
module runtime

import internal.goarch
import internal.goexperiment
import internal.goos
import internal.runtime.atomic
import internal.runtime.gc as gc_pkg
import internal.runtime.math
import internal.runtime.sys
import unsafe

const MAX_TINY_SIZE = TINY_SIZE

const TINY_SIZE_CLASS_inner = TINY_SIZE_CLASS

const MAX_SMALL_SIZE = gc_pkg::MAX_SMALL_SIZE

const PAGE_SIZE_inner_2 = 1 << gc_pkg::PAGE_SHIFT

const PAGE_MASK = PAGE_SIZE_inner_2 - 1

// Unused. Left for viewcore.
const PAGE_SIZE_inner = PAGE_SIZE_inner_2

const MIN_SIZE_FOR_MALLOC_HEADER = gc_pkg::MIN_SIZE_FOR_MALLOC_HEADER

const MALLOC_HEADER_SIZE = gc_pkg::MALLOC_HEADER_SIZE

// _64BIT = 1 on 64-bit systems, 0 on 32-bit systems
const _64BIT = (1 << (~(0 as uintptr) >> 63)) / 2

// Tiny allocator parameters, see "Tiny allocator" comment in malloc.go.
const TINY_SIZE = gc_pkg::TINY_SIZE

const TINY_SIZE_CLASS = gc_pkg::TINY_SIZE_CLASS as int8

const FIX_ALLOC_CHUNK = 16 << 10

// Per-P, per order stack segment cache size.
const STACK_CACHE_SIZE = 32 * 1024

// Number of orders that get caching. Order 0 is FixedStack
// and each successive order is twice as large.
// We want to cache 2KB, 4KB, 8KB, and 16KB stacks. Larger stacks
// will be allocated directly.
// Since FixedStack is different on different systems, we
// must vary NumStackOrders to keep the same maximum cached size.
// OS               | FixedStack | NumStackOrders
// -----------------+------------+---------------
// linux/darwin/bsd | 2KB        | 4
// windows/32       | 4KB        | 3
// windows/64       | 8KB        | 2
// plan9            | 4KB        | 3
const NUM_STACK_ORDERS = 4 - goarch::PTR_SIZE / 4 * goos::IS_WINDOWS - 1 * goos::IS_PLAN9

// HEAP_ADDR_BITS is the number of bits in a heap address. On
// amd64, addresses are sign-extended beyond heapAddrBits. On
// other arches, they are zero-extended.
// On most 64-bit platforms, we limit this to 48 bits based on a
// combination of hardware and OS limitations.
// amd64 hardware limits addresses to 48 bits, sign-extended
// to 64 bits. Addresses where the top 16 bits are not either
// all 0 or all 1 are "non-canonical" and invalid. Because of
// these "negative" addresses, we offset addresses by 1<<47
// (arenaBaseOffset) on amd64 before computing indexes into
// the heap arenas index. In 2017, amd64 hardware added
// support for 57 bit addresses; however, currently only Linux
// supports this extension and the kernel will never choose an
// address above 1<<47 unless mmap is called with a hint
// address above 1<<47 (which we never do).
// arm64 hardware (as of ARMv8) limits user addresses to 48
// bits, in the range [0, 1<<48).
// ppc64, mips64, and s390x support arbitrary 64 bit addresses
// in hardware. On Linux, Go leans on stricter OS limits. Based
// on Linux's processor.h, the user address space is limited as
// follows on 64-bit architectures:
// Architecture  Name              Maximum Value (exclusive)
// ---------------------------------------------------------------------
// amd64         TASK_SIZE_MAX     0x007ffffffff000 (47 bit addresses)
// arm64         TASK_SIZE_64      0x01000000000000 (48 bit addresses)
// ppc64{,le}    TASK_SIZE_USER64  0x00400000000000 (46 bit addresses)
// mips64{,le}   TASK_SIZE64       0x00010000000000 (40 bit addresses)
// s390x         TASK_SIZE         1<<64 (64 bit addresses)
// These limits may increase over time, but are currently at
// most 48 bits except on s390x. On all architectures, Linux
// starts placing mmap'd regions at addresses that are
// significantly below 48 bits, so even if it's possible to
// exceed Go's 48 bit limit, it's extremely unlikely in
// practice.
// On 32-bit platforms, we accept the full 32-bit address
// space because doing so is cheap.
// mips32 only has access to the low 2GB of virtual memory, so
// we further limit it to 31 bits.
// On ios/arm64, although 64-bit pointers are presumably
// available, pointers are truncated to 33 bits in iOS <14.
// Furthermore, only the top 4 GiB of the address space are
// actually available to the application. In iOS >=14, more
// of the address space is available, and the OS can now
// provide addresses outside of those 33 bits. Pick 40 bits
// as a reasonable balance between address space usage by the
// page allocator, and flexibility for what mmap'd regions
// we'll accept for the heap. We can't just move to the full
// 48 bits because this uses too much address space for older
// iOS versions.
// TODO(mknyszek): Once iOS <14 is deprecated, promote ios/arm64
// to a 48-bit address space like every other arm64 platform.
// WebAssembly currently has a limit of 4GB linear memory.
const HEAP_ADDR_BITS = _64BIT * (1 - goarch::IS_WASM) * (1 - goos::IS_IOS * goarch::IS_ARM64) * 48 + (1 - _64BIT + goarch::IS_WASM) * (32 - (goarch::IS_MIPS + goarch::IS_MIPSLE)) + 40 * goos::IS_IOS * goarch::IS_ARM64

// MAX_ALLOC is the maximum size of an allocation. On 64-bit,
// it's theoretically possible to allocate 1<<heapAddrBits bytes. On
// 32-bit, however, this is one less than 1<<32 because the
// number of bytes in the address space doesn't actually fit
// in a uintptr.
const MAX_ALLOC = (1 << HEAP_ADDR_BITS) - (1 - _64BIT) * 1

// HEAP_ARENA_BYTES is the size of a heap arena. The heap
// consists of mappings of size heapArenaBytes, aligned to
// heapArenaBytes. The initial heap mapping is one arena.
// This is currently 64MB on 64-bit non-Windows, 4MB on
// 32-bit and on Windows, and 512KB on Wasm. We use smaller
// arenas on Windows because all committed memory is charged
// to the process, even if it's not touched. Hence, for
// processes with small heaps, the mapped arena space needs
// to be commensurate. This is particularly important with
// the race detector, since it significantly amplifies the
// cost of committed memory. We use smaller arenas on Wasm
// because some Wasm programs have very small heap, and
// everything in the Wasm linear memory is charged.
const HEAP_ARENA_BYTES = 1 << LOG_HEAP_ARENA_BYTES

const HEAP_ARENA_WORDS = HEAP_ARENA_BYTES / goarch::PTR_SIZE

// LOG_HEAP_ARENA_BYTES is log_2 of heapArenaBytes. For clarity,
// prefer using heapArenaBytes where possible (we need the
// constant to compute some other constants).
const LOG_HEAP_ARENA_BYTES = (6 + 20) * (_64BIT * (1 - goos::IS_WINDOWS) * (1 - goarch::IS_WASM) * (1 - goos::IS_IOS * goarch::IS_ARM64)) + (2 + 20) * (_64BIT * goos::IS_WINDOWS) + (2 + 20) * (1 - _64BIT) + (9 + 10) * goarch::IS_WASM + (2 + 20) * goos::IS_IOS * goarch::IS_ARM64

// HEAP_ARENA_BITMAP_WORDS is the size of each heap arena's bitmap in uintptrs.
const HEAP_ARENA_BITMAP_WORDS = HEAP_ARENA_WORDS / (8 * goarch::PTR_SIZE)

const PAGES_PER_ARENA = HEAP_ARENA_BYTES / PAGE_SIZE_inner_2

// ARENA_L1_BITS is the number of bits of the arena number
// covered by the first level arena map.
// This number should be small, since the first level arena
// map requires PtrSize*(1<<arenaL1Bits) of space in the
// binary's BSS. It can be zero, in which case the first level
// index is effectively unused. There is a performance benefit
// to this, since the generated code can be more efficient,
// but comes at the cost of having a large L2 mapping.
// We use the L1 map on 64-bit Windows because the arena size
// is small, but the address space is still 48 bits, and
// there's a high cost to having a large L2.
const ARENA_L1_BITS = 6 * (_64BIT * goos::IS_WINDOWS)

// ARENA_L2_BITS is the number of bits of the arena number
// covered by the second level arena index.
// The size of each arena map allocation is proportional to
// 1<<arenaL2Bits, so it's important that this not be too
// large. 48 bits leads to 32MB arena index allocations, which
// is about the practical threshold.
const ARENA_L2_BITS = HEAP_ADDR_BITS - LOG_HEAP_ARENA_BYTES - ARENA_L1_BITS

// ARENA_L1_SHIFT is the number of bits to shift an arena frame
// number by to compute an index into the first level arena map.
const ARENA_L1_SHIFT = ARENA_L2_BITS

// ARENA_BITS is the total bits in a combined arena map index.
// This is split between the index into the L1 arena map and
// the L2 arena map.
const ARENA_BITS = ARENA_L1_BITS + ARENA_L2_BITS

// ARENA_BASE_OFFSET is the pointer value that corresponds to
// index 0 in the heap arena map.
// On amd64, the address space is 48 bits, sign extended to 64
// bits. This offset lets us handle "negative" addresses (or
// high addresses if viewed as unsigned).
// On aix/ppc64, this offset allows to keep the heapAddrBits to
// 48. Otherwise, it would be 60 in order to handle mmap addresses
// (in range 0x0a00000000000000 - 0x0afffffffffffff). But in this
// case, the memory reserved in (s *pageAlloc).init for chunks
// is causing important slowdowns.
// On other platforms, the user address space is contiguous
// and starts at 0, so no offset is necessary.
const ARENA_BASE_OFFSET = 0xffff800000000000 * goarch::IS_AMD64 + 0x0a00000000000000 * goos::IS_AIX

// A typed version of this constant that will make it into DWARF (for viewcore).
const ARENA_BASE_OFFSET_UINTPTR = ARENA_BASE_OFFSET as uintptr

// Max number of threads to run garbage collection.
// 2, 3, and 4 are all plausible maximums depending
// on the hardware details of the machine. The garbage
// collector scales well to 32 cpus.
const MAX_GCPROC = 32

// MIN_LEGAL_POINTER is the smallest possible legal pointer.
// This is the smallest possible architectural page size,
// since we assume that the first page is never mapped.
// This should agree with minZeroPage in the compiler.
const MIN_LEGAL_POINTER: uintptr = 4096

// MIN_HEAP_FOR_METADATA_HUGE_PAGES sets a threshold on when certain kinds of
// heap metadata, currently the arenas map L2 entries and page alloc bitmap
// mappings, are allowed to be backed by huge pages. If the heap goal ever
// exceeds this threshold, then huge pages are enabled.
// These numbers are chosen with the assumption that huge pages are on the
// order of a few MiB in size.
// The kind of metadata this applies to has a very low overhead when compared
// to address space used, but their constant overheads for small heaps would
// be very high if they were to be backed by huge pages (e.g. a few MiB makes
// a huge difference for an 8 MiB heap, but barely any difference for a 1 GiB
// heap). The benefit of huge pages is also not worth it for small heaps,
// because only a very, very small part of the metadata is used for small heaps.
// N.B. If the heap goal exceeds the threshold then shrinks to a very small size
// again, then huge pages will still be enabled for this mapping. The reason is that
// there's no point unless we're also returning the physical memory for these
// metadata mappings back to the OS. That would be quite complex to do in general
// as the heap is likely fragmented after a reduction in heap size.
const MIN_HEAP_FOR_METADATA_HUGE_PAGES = 1 << 30

// RANDOMIZE_HEAP_BASE indicates if the heap base address should be randomized.
// See comment in mallocinit for how the randomization is performed.
const RANDOMIZE_HEAP_BASE = goexperiment::RANDOMIZED_HEAP_BASE64 and goarch::PTR_SIZE == 8 and not IS_SBRK_PLATFORM and not RACEENABLED_inner and not MSANENABLED and not ASANENABLED

// RAND_HEAP_BASE_PREFIX_MASK is used to extract the top byte of the randomized
// heap base address.
const RAND_HEAP_BASE_PREFIX_MASK = ~((0xff << (HEAP_ADDR_BITS - 8)) as uintptr)

//x:linkname phys_page_size_inner runtime.physPageSize
// phys_page_size_inner is the size in bytes of the OS's physical pages.
// Mapping and unmapping operations must be done at multiples of
// physPageSize.
// This must be set by the OS init code (typically in osinit) before
// mallocinit.
let mutable phys_page_size_inner: uintptr

//x:linkname phys_huge_page_size_inner runtime.physHugePageSize
let mutable phys_huge_page_size_inner: uintptr

//x:linkname phys_huge_page_shift runtime.physHugePageShift
let mutable phys_huge_page_shift: uint

//x:linkname heap_rand_seed runtime.heapRandSeed
// heap_rand_seed is a random value that is populated in mallocinit if
// randomizeHeapBase is set. It is used in mallocinit, and mheap.grow, to
// randomize the base heap address.
let mutable heap_rand_seed: uintptr

//x:linkname heap_rand_seed_bits_remaining runtime.heapRandSeedBitsRemaining
let mutable heap_rand_seed_bits_remaining: integer

//x:linkname next_heap_rand_bits runtime.nextHeapRandBits
function next_heap_rand_bits(bits: integer) -> uintptr {
    if bits > heap_rand_seed_bits_remaining {
        throw("not enough heapRandSeed bits remaining")
    }
    let r = heap_rand_seed >> (64 - bits)
    heap_rand_seed <<= bits
    heap_rand_seed_bits_remaining -= bits
    return r
}

function mallocinit() {
    if gc_pkg::size_class_to_size[TINY_SIZE_CLASS_inner] != MAX_TINY_SIZE {
        throw("bad TinySizeClass")
    }
    if HEAP_ARENA_BITMAP_WORDS & (HEAP_ARENA_BITMAP_WORDS - 1) != 0 {
        throw("heapArenaBitmapWords not a power of 2")
    }
    if phys_page_size_inner == 0 {
        throw("failed to get system page size")
    }
    if phys_page_size_inner > MAX_PHYS_PAGE_SIZE {
        print("system page size (", phys_page_size_inner, ") is larger than maximum page size (", MAX_PHYS_PAGE_SIZE, ")\n")
        throw("bad system page size")
    }
    if phys_page_size_inner < MIN_PHYS_PAGE_SIZE {
        print("system page size (", phys_page_size_inner, ") is smaller than minimum page size (", MIN_PHYS_PAGE_SIZE, ")\n")
        throw("bad system page size")
    }
    if phys_page_size_inner & (phys_page_size_inner - 1) != 0 {
        print("system page size (", phys_page_size_inner, ") must be a power of 2\n")
        throw("bad system page size")
    }
    if phys_huge_page_size_inner & (phys_huge_page_size_inner - 1) != 0 {
        print("system huge page size (", phys_huge_page_size_inner, ") must be a power of 2\n")
        throw("bad system huge page size")
    }
    if phys_huge_page_size_inner > MAX_PHYS_HUGE_PAGE_SIZE {
        phys_huge_page_size_inner = 0
    }
    if phys_huge_page_size_inner != 0 {
        while 1 << phys_huge_page_shift != phys_huge_page_size_inner {
            phys_huge_page_shift += 1
        }
    }
    if PAGES_PER_ARENA % PAGES_PER_SPAN_ROOT != 0 {
        print("pagesPerArena (", PAGES_PER_ARENA, ") is not divisible by pagesPerSpanRoot (", PAGES_PER_SPAN_ROOT, ")\n")
        throw("bad pagesPerSpanRoot")
    }
    if PAGES_PER_ARENA % PAGES_PER_RECLAIMER_CHUNK != 0 {
        print("pagesPerArena (", PAGES_PER_ARENA, ") is not divisible by pagesPerReclaimerChunk (", PAGES_PER_RECLAIMER_CHUNK, ")\n")
        throw("bad pagesPerReclaimerChunk")
    }
    let mutable min_size_for_malloc_header_is_size_class = false
    let mutable size_classes_up_to_min_size_for_malloc_header_are_one_page = true
    {
        let mutable i = 0
        while i < gc_pkg::size_class_to_size.length() {
            if gc_pkg::size_class_to_n_pages[i] > 1 {
                size_classes_up_to_min_size_for_malloc_header_are_one_page = false
            }
            if gc_pkg::MIN_SIZE_FOR_MALLOC_HEADER == gc_pkg::size_class_to_size[i] as uintptr {
                min_size_for_malloc_header_is_size_class = true
                break
            }
            i += 1
        }
    }
    if not min_size_for_malloc_header_is_size_class {
        throw("min size of malloc header is not a size class boundary")
    }
    if not size_classes_up_to_min_size_for_malloc_header_are_one_page {
        throw("expected all size classes up to min size for malloc header to fit in one-page spans")
    }
    if gc_pkg::MIN_SIZE_FOR_MALLOC_HEADER / goarch::PTR_SIZE > 8 * goarch::PTR_SIZE {
        throw("max pointer/scan bitmap size for headerless objects is too large")
    }
    if MIN_TAG_BITS > TAG_BITS {
        throw("tagBits too small")
    }
    mheap_.init()
    mcache0 = allocmcache()
    lock_init(&gc_bits_arenas.lock, LOCK_RANK_GC_BITS_ARENAS)
    lock_init(&prof_insert_lock, LOCK_RANK_PROF_INSERT)
    lock_init(&prof_block_lock, LOCK_RANK_PROF_BLOCK)
    lock_init(&prof_mem_active_lock, LOCK_RANK_PROF_MEM_ACTIVE)
    for i in 0..<prof_mem_future_lock.length() {
        lock_init(&prof_mem_future_lock[i], LOCK_RANK_PROF_MEM_FUTURE)
    }
    lock_init(&global_alloc.mutex, LOCK_RANK_GLOBAL_ALLOC)
    if IS_SBRK_PLATFORM {
    } else if goarch::PTR_SIZE == 8 {
        let mutable rand_heap_base: uintptr = 0
        let mutable rand_heap_base_prefix: byte = 0
        let rand_heap_addr_bits = HEAP_ADDR_BITS - 1 - goarch::IS_AMD64 * 1
        if RANDOMIZE_HEAP_BASE {
            (heap_rand_seed, heap_rand_seed_bits_remaining) = (bootstrap_rand() as uintptr, 64)
            let top_bits = rand_heap_addr_bits - LOG_HEAP_ARENA_BYTES
            rand_heap_base = next_heap_rand_bits(top_bits) << (rand_heap_addr_bits - top_bits)
            rand_heap_base = align_up_inner(rand_heap_base, HEAP_ARENA_BYTES)
            rand_heap_base_prefix = (rand_heap_base >> (rand_heap_addr_bits - 8)) as byte
        }
        let mutable vma_size: integer = 0
        if GOARCH == "riscv64" {
            vma_size = sys::len64(getg_inner().m.g0.stack.hi as uint64) + 1
            if RACEENABLED_inner and vma_size != 39 and vma_size != 48 {
                println("vma size = ", vma_size)
                throw("riscv64 vma size is unknown and race mode is enabled")
            }
        }
        {
            let mutable i = 0x7f
            while i >= 0 {
                let mutable p: uintptr = 0
                when {
                    RACEENABLED_inner and GOARCH == "riscv64" and vma_size == 39 => {
                        p = ((i as uintptr) << 28) | (UINTPTR_MASK & (0x0013 << 28))
                        if p >= UINTPTR_MASK & 0x000f00000000 {
                            i -= 1
                            continue
                        }
                    }
                    RACEENABLED_inner => {
                        p = ((i as uintptr) << 32) | (UINTPTR_MASK & (0x00c0 << 32))
                        if p >= UINTPTR_MASK & 0x00e000000000 {
                            i -= 1
                            continue
                        }
                    }
                    RANDOMIZE_HEAP_BASE => {
                        let prefix = ((rand_heap_base_prefix + (i as byte)) as uintptr) << (rand_heap_addr_bits - 8)
                        p = prefix | (rand_heap_base & RAND_HEAP_BASE_PREFIX_MASK)
                    }
                    GOARCH == "arm64" and GOOS == "ios" => {
                        p = ((i as uintptr) << 40) | (UINTPTR_MASK & (0x0013 << 28))
                    }
                    GOARCH == "arm64" => {
                        p = ((i as uintptr) << 40) | (UINTPTR_MASK & (0x0040 << 32))
                    }
                    GOARCH == "riscv64" and vma_size == 39 => {
                        p = ((i as uintptr) << 32) | (UINTPTR_MASK & (0x0013 << 28))
                    }
                    GOOS == "aix" => {
                        if i == 0 {
                            i -= 1
                            continue
                        }
                        p = ((i as uintptr) << 40) | (UINTPTR_MASK & (0xa0 << 52))
                    }
                    _ => {
                        p = ((i as uintptr) << 40) | (UINTPTR_MASK & (0x00c0 << 32))
                    }
                }
                let mutable hint_list = &mheap_.arena_hints
                if (not RACEENABLED_inner and i > 0x3f) or (RACEENABLED_inner and i > 0x5f) {
                    hint_list = &mheap_.user_arena.arena_hints
                }
                let mutable hint = mheap_.arena_hint_alloc.alloc() as &ArenaHint
                hint.addr = p
                (hint.next, *hint_list) = (*hint_list, hint)
                i -= 1
            }
        }
    } else {
        const ARENA_META_SIZE = (1 << ARENA_BITS) * unsafe::sizeof(HeapArena {})
        let meta = sys_reserve(nil, ARENA_META_SIZE, "heap reservation") as uintptr
        if meta != 0 {
            mheap_.heap_arena_alloc.init(meta, ARENA_META_SIZE, true)
        }
        let proc_brk = sbrk0()
        let mutable p = firstmoduledata.end
        if p < proc_brk {
            p = proc_brk
        }
        if mheap_.heap_arena_alloc.next <= p and p < mheap_.heap_arena_alloc.end {
            p = mheap_.heap_arena_alloc.end
        }
        p = align_up_inner(p + (256 << 10), HEAP_ARENA_BYTES)
        let arena_sizes: [uintptr] = [512 << 20, 256 << 20, 128 << 20]
        for arena_size in arena_sizes {
            let (a, size) = sys_reserve_aligned(p as unsafe::Pointer, arena_size, HEAP_ARENA_BYTES, "heap reservation")
            if a != nil {
                mheap_.arena.init(a as uintptr, size, false)
                p = mheap_.arena.end
                break
            }
        }
        let mutable hint = mheap_.arena_hint_alloc.alloc() as &ArenaHint
        hint.addr = p
        (hint.next, mheap_.arena_hints) = (mheap_.arena_hints, hint)
        let mutable user_arena_hint = mheap_.arena_hint_alloc.alloc() as &ArenaHint
        user_arena_hint.addr = p
        (user_arena_hint.next, mheap_.user_arena.arena_hints) = (mheap_.user_arena.arena_hints, user_arena_hint)
    }
    gc_controller.memory_limit.store(math::MAX_INT64)
}

// Mheap.sys_alloc allocates heap arena space for at least n bytes. The
// returned pointer is always heapArenaBytes-aligned and backed by
// h.arenas metadata. The returned size is always a multiple of
// heapArenaBytes. sysAlloc returns nil on failure.
// There is no corresponding free function.
// hintList is a list of hint addresses for where to allocate new
// heap arenas. It must be non-nil.
// sysAlloc returns a memory region in the Reserved state. This region must
// be transitioned to Prepared and then Ready before use.
// arenaList is the list the arena should be added to.
// h must be locked.
function (mutable h: &Mheap).sys_alloc(mutable n: uintptr, mutable hint_list: &&ArenaHint, mutable arena_list: &[ArenaIdx]) -> (unsafe::Pointer, uintptr) {
    let mutable v: unsafe::Pointer = nil
    let mutable size: uintptr = 0
    assert_lock_held(&h.lock)
    n = align_up_inner(n, HEAP_ARENA_BYTES)
    if hint_list == &h.arena_hints {
        v = h.arena.alloc(n, HEAP_ARENA_BYTES, &gc_controller.heap_released, "heap")
        if v != nil {
            size = n
            jump 'mapped
        }
    }
    while *hint_list != nil {
        let mutable hint = *hint_list
        let mutable p = hint.addr
        if hint.down {
            p -= n
        }
        if p + n < p {
            v = nil
        } else if arena_index(p + n - 1) >= 1 << ARENA_BITS {
            v = nil
        } else {
            v = sys_reserve(p as unsafe::Pointer, n, "heap reservation")
        }
        if p == v as uintptr {
            if not hint.down {
                p += n
            }
            hint.addr = p
            size = n
            break
        }
        if v != nil {
            sys_unreserve(v, n)
        }
        *hint_list = hint.next
        h.arena_hint_alloc.free(hint as unsafe::Pointer)
    }
    if size == 0 {
        if RACEENABLED_inner {
            throw("too many address space collisions for -race mode")
        }
        (v, size) = sys_reserve_aligned(nil, n, HEAP_ARENA_BYTES, "heap")
        if v == nil {
            return (nil, 0)
        }
        let mutable hint = h.arena_hint_alloc.alloc() as &ArenaHint
        (hint.addr, hint.down) = (v as uintptr, true)
        (hint.next, mheap_.arena_hints) = (mheap_.arena_hints, hint)
        hint = h.arena_hint_alloc.alloc() as &ArenaHint
        hint.addr = (v as uintptr) + size
        (hint.next, mheap_.arena_hints) = (mheap_.arena_hints, hint)
    }
    {
        let mutable bad: string = ""
        let p = v as uintptr
        if p + size < p {
            bad = "region exceeds uintptr range"
        } else if arena_index(p) >= 1 << ARENA_BITS {
            bad = "base outside usable address space"
        } else if arena_index(p + size - 1) >= 1 << ARENA_BITS {
            bad = "end outside usable address space"
        }
        if bad != "" {
            print("runtime: memory allocated by OS [", p as hex, ", ", (p + size) as hex, ") not in usable address space: ", bad, "\n")
            throw("memory reservation exceeds address space limit")
        }
    }
    if (v as uintptr) & (HEAP_ARENA_BYTES - 1) != 0 {
        throw("misrounded allocation in sysAlloc")
    }
    label 'mapped:
    if VALGRINDENABLED {
        valgrind_create_mempool(v)
        valgrind_make_mem_no_access(v, size)
    }
    {
        let mutable ri = arena_index(v as uintptr)
        while ri <= arena_index((v as uintptr) + size - 1) {
            let mutable l2 = h.arenas[ri.l1()]
            if l2 == nil {
                l2 = sys_alloc_os(unsafe::sizeof(*l2), "heap index") as &[&HeapArena; 1 << ARENA_L2_BITS]
                if l2 == nil {
                    throw("out of memory allocating heap arena map")
                }
                if h.arenas_huge_pages {
                    sys_huge_page(l2 as unsafe::Pointer, unsafe::sizeof(*l2))
                } else {
                    sys_no_huge_page(l2 as unsafe::Pointer, unsafe::sizeof(*l2))
                }
                atomic::storep_no_wb((&h.arenas[ri.l1()]) as unsafe::Pointer, l2 as unsafe::Pointer)
            }
            if l2[ri.l2()] != nil {
                throw("arena already initialized")
            }
            let mutable r: &HeapArena = nil
            r = h.heap_arena_alloc.alloc(unsafe::sizeof(*r), goarch::PTR_SIZE, &memstats.gc_misc_sys, "heap metadata") as &HeapArena
            if r == nil {
                r = persistentalloc(unsafe::sizeof(*r), goarch::PTR_SIZE, &memstats.gc_misc_sys) as &HeapArena
                if r == nil {
                    throw("out of memory allocating heap arena metadata")
                }
            }
            if (*arena_list).length() == (*arena_list).capacity() {
                let mutable size = 2 * ((*arena_list).capacity() as uintptr) * goarch::PTR_SIZE
                if size == 0 {
                    size = phys_page_size_inner
                }
                let new_array = persistentalloc(size, goarch::PTR_SIZE, &memstats.gc_misc_sys) as &NotInHeap
                if new_array == nil {
                    throw("out of memory allocating allArenas")
                }
                let old_slice = *arena_list
                *((&(*arena_list)) as unsafe::Pointer as &NotInHeapSlice) = NotInHeapSlice { array: new_array, len: (*arena_list).length(), cap: (size / goarch::PTR_SIZE) as integer }
                (*arena_list).copy_from(old_slice)
            }
            *arena_list = (*arena_list)[..<(*arena_list).length() + 1]
            (*arena_list)[(*arena_list).length() - 1] = ri
            atomic::storep_no_wb((&l2[ri.l2()]) as unsafe::Pointer, r as unsafe::Pointer)
            ri += 1
        }
    }
    if RACEENABLED_inner {
        racemapshadow(v, size)
    }
    return (v, size)
}

// Mheap.enable_metadata_huge_pages enables huge pages for various sources of heap metadata.
// A note on latency: for sufficiently small heaps (<10s of GiB) this function will take constant
// time, but may take time proportional to the size of the mapped heap beyond that.
// This function is idempotent.
// The heap lock must not be held over this operation, since it will briefly acquire
// the heap lock.
// Must be called on the system stack because it acquires the heap lock.
//x:systemstack
function (mutable h: &Mheap).enable_metadata_huge_pages() {
    h.pages.enable_chunk_huge_pages()
    lock_inner(&h.lock)
    if h.arenas_huge_pages {
        unlock_inner(&h.lock)
        return
    }
    h.arenas_huge_pages = true
    unlock_inner(&h.lock)
    for i in 0..<h.arenas.length() {
        let l2 = atomic::loadp((&h.arenas[i]) as unsafe::Pointer) as &[&HeapArena; 1 << ARENA_L2_BITS]
        if l2 == nil {
            continue
        }
        sys_huge_page(l2 as unsafe::Pointer, unsafe::sizeof(*l2))
    }
}

// base address for all 0-byte allocations
let mutable zerobase: uintptr

//x:linkname next_free_fast runtime.nextFreeFast
// next_free_fast returns the next free object if one is quickly available.
// Otherwise it returns 0.
function next_free_fast(mutable s: &Mspan) -> Gclinkptr {
    let the_bit = sys::trailing_zeros64(s.alloc_cache)
    if the_bit < 64 {
        let result = s.freeindex + (the_bit as uint16)
        if result < s.nelems {
            let freeidx = result + 1
            if freeidx % 64 == 0 and freeidx != s.nelems {
                return 0
            }
            s.alloc_cache >>= (the_bit + 1) as uint
            s.freeindex = freeidx
            s.alloc_count += 1
            return ((result as uintptr) * s.elemsize + s.base()) as Gclinkptr
        }
    }
    return 0
}

// Mcache.next_free returns the next free object from the cached span if one is available.
// Otherwise it refills the cache with a span with an available object and
// returns that object along with a flag indicating that this was a heavy
// weight allocation. If it is a heavy weight allocation the caller must
// determine whether a new GC cycle needs to be started or if the GC is active
// whether this task needs to assist the GC.
// Must run in a non-preemptible context since otherwise the owner of
// c could change.
function (mutable c: &Mcache).next_free(spc: SpanClass) -> (Gclinkptr, &Mspan, boolean) {
    let mutable v: Gclinkptr = 0
    let mutable s: &Mspan = nil
    let mutable check_gc_trigger: boolean = false
    s = c.alloc[spc]
    check_gc_trigger = false
    let mutable free_index = s.next_free_index()
    if free_index == s.nelems {
        if s.alloc_count != s.nelems {
            println("runtime: s.allocCount=", s.alloc_count, "s.nelems=", s.nelems)
            throw("s.allocCount != s.nelems && freeIndex == s.nelems")
        }
        c.refill(spc)
        check_gc_trigger = true
        s = c.alloc[spc]
        free_index = s.next_free_index()
    }
    if free_index >= s.nelems {
        throw("freeIndex is not valid")
    }
    v = ((free_index as uintptr) * s.elemsize + s.base()) as Gclinkptr
    s.alloc_count += 1
    if s.alloc_count > s.nelems {
        println("s.allocCount=", s.alloc_count, "s.nelems=", s.nelems)
        throw("s.allocCount > s.nelems")
    }
    return (v, s, check_gc_trigger)
}

// DOUBLE_CHECK_MALLOC enables a bunch of extra checks to malloc to double-check
// that various invariants are upheld.
// We might consider turning these on by default; many of them previously were.
// They account for a few % of mallocgc's cost though, which does matter somewhat
// at scale. (When testing changes to malloc, consider enabling this, and also
// some function-local 'doubleCheck' consts such as in mbitmap.go currently.)
const DOUBLE_CHECK_MALLOC = false

// SIZE_SPECIALIZED_MALLOC_ENABLED_inner is the set of conditions where we enable the size-specialized
// mallocgc implementation: the experiment must be enabled, and none of the sanitizers should
// be enabled. The tables used to select the size-specialized malloc function do not compile
// properly on plan9, so size-specialized malloc is also disabled on plan9.
const SIZE_SPECIALIZED_MALLOC_ENABLED_inner = goexperiment::SIZE_SPECIALIZED_MALLOC and GOOS != "plan9" and not ASANENABLED and not RACEENABLED_inner and not MSANENABLED and not VALGRINDENABLED

// RUNTIME_FREEGC_ENABLED_inner is the set of conditions where we enable the runtime.freegc
// implementation and the corresponding allocation-related changes: the experiment must be
// enabled, and none of the memory sanitizers should be enabled. We allow the race detector,
// in contrast to sizeSpecializedMallocEnabled.
// TODO(thepudds): it would be nice to check Valgrind integration, though there are some hints
// there might not be any canned tests in tree for Go's integration with Valgrind.
const RUNTIME_FREEGC_ENABLED_inner = goexperiment::RUNTIME_FREEGC and not ASANENABLED and not MSANENABLED and not VALGRINDENABLED

// Allocate an object of size bytes.
// Small objects are allocated from the per-P cache's free lists.
// Large objects (> 32 kB) are allocated straight from the heap.
// mallocgc should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/gopkg
// - github.com/bytedance/sonic
// - github.com/cloudwego/frugal
// - github.com/cockroachdb/cockroach
// - github.com/cockroachdb/pebble
// - github.com/ugorji/go/codec
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname mallocgc runtime.mallocgc
function mallocgc(mutable size: uintptr, mutable typ: &Type, needzero: boolean) -> unsafe::Pointer {
    if DOUBLE_CHECK_MALLOC {
        if gcphase == G_CMARKTERMINATION {
            throw("mallocgc called with gcphase == _GCmarktermination")
        }
    }
    if size == 0 {
        return (&zerobase) as unsafe::Pointer
    }
    if SIZE_SPECIALIZED_MALLOC_ENABLED_inner and size < malloc_no_scan_table.length() as uintptr {
        if typ == nil or not typ.pointers() {
            if size >= MAX_TINY_SIZE {
                return malloc_no_scan_table[size](size, typ, needzero)
            }
            return mallocgc_tiny_sc2(size, typ, needzero)
        } else {
            if not needzero {
                throw("objects with pointers must be zeroed")
            }
            return malloc_scan_table[size](size, typ, needzero)
        }
    }
    lock_rank_may_queue_finalizer()
    if debug.malloc {
        {
            let x = pre_mallocgc_debug(size, typ)
            if x != nil {
                return x
            }
        }
    }
    let mutable asan_rz: uintptr = 0
    if ASANENABLED {
        asan_rz = red_zone_size(size)
        size += asan_rz
    }
    if gc_blacken_enabled != 0 {
        deduct_assist_credit(size)
    }
    let mutable x: unsafe::Pointer = nil
    let mutable elemsize: uintptr = 0
    if SIZE_SPECIALIZED_MALLOC_ENABLED_inner {
        if size <= MAX_SMALL_SIZE - gc_pkg::MALLOC_HEADER_SIZE {
            if typ == nil or not typ.pointers() {
                (x, elemsize) = mallocgc_small_noscan(size, typ, needzero)
            } else {
                if not needzero {
                    throw("objects with pointers must be zeroed")
                }
                if heap_bits_in_span(size) {
                    (x, elemsize) = mallocgc_small_scan_no_header(size, typ)
                } else {
                    (x, elemsize) = mallocgc_small_scan_header(size, typ)
                }
            }
        } else {
            (x, elemsize) = mallocgc_large(size, typ, needzero)
        }
    } else {
        if size <= MAX_SMALL_SIZE - gc_pkg::MALLOC_HEADER_SIZE {
            if typ == nil or not typ.pointers() {
                let gp = getg_inner()
                if size < MAX_TINY_SIZE and gp.secret == 0 {
                    (x, elemsize) = mallocgc_tiny(size, typ)
                } else {
                    (x, elemsize) = mallocgc_small_noscan(size, typ, needzero)
                }
            } else {
                if not needzero {
                    throw("objects with pointers must be zeroed")
                }
                if heap_bits_in_span(size) {
                    (x, elemsize) = mallocgc_small_scan_no_header(size, typ)
                } else {
                    (x, elemsize) = mallocgc_small_scan_header(size, typ)
                }
            }
        } else {
            (x, elemsize) = mallocgc_large(size, typ, needzero)
        }
    }
    let gp = getg_inner()
    if goexperiment::RUNTIME_SECRET and gp.secret > 0 {
        add_secret(x, size)
    }
    if RACEENABLED_inner {
        racemalloc(x, size - asan_rz)
    }
    if MSANENABLED {
        msanmalloc(x, size - asan_rz)
    }
    if ASANENABLED {
        let mutable frag = elemsize - size
        if typ != nil and typ.pointers() and not heap_bits_in_span(elemsize) and size <= MAX_SMALL_SIZE - gc_pkg::MALLOC_HEADER_SIZE {
            frag -= gc_pkg::MALLOC_HEADER_SIZE
        }
        asanpoison(unsafe::add(x, size - asan_rz), asan_rz)
        asanunpoison(x, size - asan_rz)
    }
    if VALGRINDENABLED {
        valgrind_malloc(x, size - asan_rz)
    }
    if gc_blacken_enabled != 0 and elemsize != 0 {
        {
            let mutable assist_g = getg_inner().m.curg
            if assist_g != nil {
                assist_g.gc_assist_bytes -= (elemsize - size) as int64
            }
        }
    }
    if debug.malloc {
        post_mallocgc_debug(x, elemsize, typ)
    }
    return x
}

//x:linkname mallocgc_tiny runtime.mallocgcTiny
function mallocgc_tiny(size: uintptr, mutable typ: &Type) -> (unsafe::Pointer, uintptr) {
    let mutable mp = acquirem_inner()
    if DOUBLE_CHECK_MALLOC {
        if mp.mallocing != 0 {
            throw("malloc deadlock")
        }
        if mp.gsignal == getg_inner() {
            throw("malloc during signal")
        }
        if typ != nil and typ.pointers() {
            throw("expected noscan for tiny alloc")
        }
    }
    mp.mallocing = 1
    let mutable c = get_m_cache(mp)
    let mutable off = c.tinyoffset
    if size & 7 == 0 {
        off = align_up_inner(off, 8)
    } else if goarch::PTR_SIZE == 4 and size == 12 {
        off = align_up_inner(off, 8)
    } else if size & 3 == 0 {
        off = align_up_inner(off, 4)
    } else if size & 1 == 0 {
        off = align_up_inner(off, 2)
    }
    if off + size <= MAX_TINY_SIZE and c.tiny != 0 {
        let x = (c.tiny + off) as unsafe::Pointer
        c.tinyoffset = off + size
        c.tiny_allocs += 1
        mp.mallocing = 0
        releasem_inner(mp)
        return (x, 0)
    }
    let mutable check_gc_trigger = false
    let mutable span = c.alloc[TINY_SPAN_CLASS]
    let mutable v = next_free_fast(span)
    if v == 0 {
        (v, span, check_gc_trigger) = c.next_free(TINY_SPAN_CLASS)
    }
    let mutable x = v as unsafe::Pointer
    (x as &[uint64; 2])[0] = 0
    (x as &[uint64; 2])[1] = 0
    if not RACEENABLED_inner and (size < c.tinyoffset or c.tiny == 0) {
        c.tiny = x as uintptr
        c.tinyoffset = size
    }
    publication_barrier()
    if write_barrier.enabled {
        gcmarknewobject(span, x as uintptr)
    } else {
        span.free_index_for_scan = span.freeindex
    }
    c.next_sample -= span.elemsize as int64
    if c.next_sample < 0 or mem_profile_rate != c.mem_prof_rate {
        profilealloc(mp, x, span.elemsize)
    }
    mp.mallocing = 0
    releasem_inner(mp)
    if check_gc_trigger {
        {
            let t = GcTrigger { kind: GC_TRIGGER_HEAP }
            if t.test() {
                gc_start(t)
            }
        }
    }
    if RACEENABLED_inner {
        x = add(x, span.elemsize - size)
    }
    return (x, span.elemsize)
}

//x:linkname mallocgc_small_noscan runtime.mallocgcSmallNoscan
function mallocgc_small_noscan(mutable size: uintptr, mutable typ: &Type, needzero: boolean) -> (unsafe::Pointer, uintptr) {
    let mutable mp = acquirem_inner()
    if DOUBLE_CHECK_MALLOC {
        if mp.mallocing != 0 {
            throw("malloc deadlock")
        }
        if mp.gsignal == getg_inner() {
            throw("malloc during signal")
        }
        if typ != nil and typ.pointers() {
            throw("expected noscan type for noscan alloc")
        }
    }
    mp.mallocing = 1
    let mutable check_gc_trigger = false
    let mutable c = get_m_cache(mp)
    let mutable sizeclass: uint8 = 0
    if size <= gc_pkg::SMALL_SIZE_MAX - 8 {
        sizeclass = gc_pkg::size_to_size_class8[div_round_up(size, gc_pkg::SMALL_SIZE_DIV)]
    } else {
        sizeclass = gc_pkg::size_to_size_class128[div_round_up(size - gc_pkg::SMALL_SIZE_MAX, gc_pkg::LARGE_SIZE_DIV)]
    }
    size = gc_pkg::size_class_to_size[sizeclass] as uintptr
    let spc = make_span_class(sizeclass, true)
    let mutable span = c.alloc[spc]
    if RUNTIME_FREEGC_ENABLED_inner and c.has_reusable_noscan(spc) {
        let x = mallocgc_small_noscan_reuse(c, span, spc, size, needzero)
        mp.mallocing = 0
        releasem_inner(mp)
        return (x, size)
    }
    let mutable v = next_free_fast(span)
    if v == 0 {
        (v, span, check_gc_trigger) = c.next_free(spc)
    }
    let x = v as unsafe::Pointer
    if needzero and span.needzero != 0 {
        memclr_no_heap_pointers_inner(x, size)
    }
    publication_barrier()
    if write_barrier.enabled {
        gcmarknewobject(span, x as uintptr)
    } else {
        span.free_index_for_scan = span.freeindex
    }
    c.next_sample -= size as int64
    if c.next_sample < 0 or mem_profile_rate != c.mem_prof_rate {
        profilealloc(mp, x, size)
    }
    mp.mallocing = 0
    releasem_inner(mp)
    if check_gc_trigger {
        {
            let t = GcTrigger { kind: GC_TRIGGER_HEAP }
            if t.test() {
                gc_start(t)
            }
        }
    }
    return (x, size)
}

//x:linkname mallocgc_small_noscan_reuse runtime.mallocgcSmallNoscanReuse
// mallocgc_small_noscan_reuse returns a previously freed noscan object after preparing it for reuse.
// It must only be called if hasReusableNoscan returned true.
function mallocgc_small_noscan_reuse(mutable c: &Mcache, mutable span: &Mspan, spc: SpanClass, size: uintptr, needzero: boolean) -> unsafe::Pointer {
    let (v, _re_0_1) = c.next_reusable_no_scan(span, spc)
    span = _re_0_1
    let x = v as unsafe::Pointer
    if gc_blacken_enabled != 0 {
        add_assist_credit(size)
    }
    if needzero {
        memclr_no_heap_pointers_inner(x, size)
    }
    publication_barrier()
    if write_barrier.enabled {
        gcmarknewobject(span, x as uintptr)
    }
    return x
}

//x:linkname mallocgc_small_scan_no_header runtime.mallocgcSmallScanNoHeader
function mallocgc_small_scan_no_header(mutable size: uintptr, mutable typ: &Type) -> (unsafe::Pointer, uintptr) {
    let mutable mp = acquirem_inner()
    if DOUBLE_CHECK_MALLOC {
        if mp.mallocing != 0 {
            throw("malloc deadlock")
        }
        if mp.gsignal == getg_inner() {
            throw("malloc during signal")
        }
        if typ == nil or not typ.pointers() {
            throw("noscan allocated in scan-only path")
        }
        if not heap_bits_in_span(size) {
            throw("heap bits in not in span for non-header-only path")
        }
    }
    mp.mallocing = 1
    let mutable check_gc_trigger = false
    let mutable c = get_m_cache(mp)
    let sizeclass = gc_pkg::size_to_size_class8[div_round_up(size, gc_pkg::SMALL_SIZE_DIV)]
    let spc = make_span_class(sizeclass, false)
    let mutable span = c.alloc[spc]
    let mutable v = next_free_fast(span)
    if v == 0 {
        (v, span, check_gc_trigger) = c.next_free(spc)
    }
    let x = v as unsafe::Pointer
    if span.needzero != 0 {
        memclr_no_heap_pointers_inner(x, size)
    }
    if goarch::PTR_SIZE == 8 and sizeclass == 1 {
        c.scan_alloc += 8
    } else {
        c.scan_alloc += heap_set_type_no_header(x as uintptr, size, typ, span)
    }
    size = gc_pkg::size_class_to_size[sizeclass] as uintptr
    publication_barrier()
    if write_barrier.enabled {
        gcmarknewobject(span, x as uintptr)
    } else {
        span.free_index_for_scan = span.freeindex
    }
    c.next_sample -= size as int64
    if c.next_sample < 0 or mem_profile_rate != c.mem_prof_rate {
        profilealloc(mp, x, size)
    }
    mp.mallocing = 0
    releasem_inner(mp)
    if check_gc_trigger {
        {
            let t = GcTrigger { kind: GC_TRIGGER_HEAP }
            if t.test() {
                gc_start(t)
            }
        }
    }
    return (x, size)
}

//x:linkname mallocgc_small_scan_header runtime.mallocgcSmallScanHeader
function mallocgc_small_scan_header(mutable size: uintptr, mutable typ: &Type) -> (unsafe::Pointer, uintptr) {
    let mutable mp = acquirem_inner()
    if DOUBLE_CHECK_MALLOC {
        if mp.mallocing != 0 {
            throw("malloc deadlock")
        }
        if mp.gsignal == getg_inner() {
            throw("malloc during signal")
        }
        if typ == nil or not typ.pointers() {
            throw("noscan allocated in scan-only path")
        }
        if heap_bits_in_span(size) {
            throw("heap bits in span for header-only path")
        }
    }
    mp.mallocing = 1
    let mutable check_gc_trigger = false
    let mutable c = get_m_cache(mp)
    size += gc_pkg::MALLOC_HEADER_SIZE
    let mutable sizeclass: uint8 = 0
    if size <= gc_pkg::SMALL_SIZE_MAX - 8 {
        sizeclass = gc_pkg::size_to_size_class8[div_round_up(size, gc_pkg::SMALL_SIZE_DIV)]
    } else {
        sizeclass = gc_pkg::size_to_size_class128[div_round_up(size - gc_pkg::SMALL_SIZE_MAX, gc_pkg::LARGE_SIZE_DIV)]
    }
    size = gc_pkg::size_class_to_size[sizeclass] as uintptr
    let spc = make_span_class(sizeclass, false)
    let mutable span = c.alloc[spc]
    let mutable v = next_free_fast(span)
    if v == 0 {
        (v, span, check_gc_trigger) = c.next_free(spc)
    }
    let mutable x = v as unsafe::Pointer
    if span.needzero != 0 {
        memclr_no_heap_pointers_inner(x, size)
    }
    let header = x as &&Type
    x = add(x, gc_pkg::MALLOC_HEADER_SIZE)
    c.scan_alloc += heap_set_type_small_header(x as uintptr, size - gc_pkg::MALLOC_HEADER_SIZE, typ, header, span)
    publication_barrier()
    if write_barrier.enabled {
        gcmarknewobject(span, x as uintptr)
    } else {
        span.free_index_for_scan = span.freeindex
    }
    c.next_sample -= size as int64
    if c.next_sample < 0 or mem_profile_rate != c.mem_prof_rate {
        profilealloc(mp, x, size)
    }
    mp.mallocing = 0
    releasem_inner(mp)
    if check_gc_trigger {
        {
            let t = GcTrigger { kind: GC_TRIGGER_HEAP }
            if t.test() {
                gc_start(t)
            }
        }
    }
    return (x, size)
}

//x:linkname mallocgc_large runtime.mallocgcLarge
function mallocgc_large(mutable size: uintptr, mutable typ: &Type, needzero: boolean) -> (unsafe::Pointer, uintptr) {
    let mutable mp = acquirem_inner()
    if DOUBLE_CHECK_MALLOC {
        if mp.mallocing != 0 {
            throw("malloc deadlock")
        }
        if mp.gsignal == getg_inner() {
            throw("malloc during signal")
        }
    }
    mp.mallocing = 1
    let mutable c = get_m_cache(mp)
    let mutable span = c.alloc_large(size, typ == nil or not typ.pointers())
    span.freeindex = 1
    span.alloc_count = 1
    span.large_type = nil
    size = span.elemsize
    let x = span.base() as unsafe::Pointer
    publication_barrier()
    if write_barrier.enabled {
        gcmarknewobject(span, x as uintptr)
    } else {
        span.free_index_for_scan = span.freeindex
    }
    c.next_sample -= size as int64
    if c.next_sample < 0 or mem_profile_rate != c.mem_prof_rate {
        profilealloc(mp, x, size)
    }
    mp.mallocing = 0
    releasem_inner(mp)
    {
        let t = GcTrigger { kind: GC_TRIGGER_HEAP }
        if t.test() {
            gc_start(t)
        }
    }
    if needzero and span.needzero != 0 {
        memclr_no_heap_pointers_chunked(size, x)
    }
    mp = acquirem_inner()
    if typ != nil and typ.pointers() {
        get_m_cache(mp).scan_alloc += heap_set_type_large(x as uintptr, size, typ, span)
    }
    publication_barrier()
    releasem_inner(mp)
    return (x, size)
}

//x:linkname pre_mallocgc_debug runtime.preMallocgcDebug
function pre_mallocgc_debug(size: uintptr, typ: &Type) -> unsafe::Pointer {
    if debug.sbrk != 0 {
        let mutable align = 16 as uintptr
        if typ != nil {
            if size & 7 == 0 {
                align = 8
            } else if size & 3 == 0 {
                align = 4
            } else if size & 1 == 0 {
                align = 2
            } else {
                align = 1
            }
        }
        return persistentalloc(size, align, &memstats.other_sys)
    }
    if inittrace.active and inittrace.id == getg_inner().goid {
        inittrace.allocs += 1
    }
    return nil
}

//x:linkname post_mallocgc_debug runtime.postMallocgcDebug
function post_mallocgc_debug(x: unsafe::Pointer, elemsize: uintptr, typ: &Type) {
    if inittrace.active and inittrace.id == getg_inner().goid {
        inittrace.bytes += elemsize as uint64
    }
    if trace_alloc_free_enabled() {
        let trace = trace_acquire()
        if trace.ok() {
            trace.heap_object_alloc(x as uintptr, typ)
            trace_release(trace)
        }
    }
    if debug.checkfinalizers != 0 and elemsize == 0 {
        set_tiny_block_context(align_down(x as uintptr, MAX_TINY_SIZE) as unsafe::Pointer)
    }
}

//x:linkname add_assist_credit runtime.addAssistCredit
// add_assist_credit is like deductAssistCredit,
// but adds credit rather than removes,
// and never calls gcAssistAlloc.
function add_assist_credit(size: uintptr) {
    let mutable assist_g = getg_inner()
    if assist_g.m.curg != nil {
        assist_g = assist_g.m.curg
    }
    assist_g.gc_assist_bytes += size as int64
}

// DOUBLE_CHECK_REUSABLE enables some additional invariant checks for the
// runtime.freegc and reusable objects. Note that some of these checks alter timing,
// and it is good to test changes with and without this enabled.
const DOUBLE_CHECK_REUSABLE = false

// DEBUG_REUSABLE_LOG enables some printlns for runtime.freegc and reusable objects.
const DEBUG_REUSABLE_LOG = false

//x:linkname freegc_inner runtime.freegc
// freegc_inner records that a heap object is reusable and available for
// immediate reuse in a subsequent mallocgc allocation, without
// needing to wait for the GC cycle to progress.
// The information is recorded in a free list stored in the
// current P's mcache. The caller must pass in the user size
// and whether the object has pointers, which allows a faster free
// operation.
// freegc must be called by the effective owner of ptr who knows
// the pointer is logically dead, with no possible aliases that might
// be used past that moment. In other words, ptr must be the
// last and only pointer to its referent.
// The intended caller is the compiler.
// Note: please do not send changes that attempt to add freegc calls
// to the standard library.
// ptr must point to a heap object or into the current g's stack,
// in which case freegc is a no-op. In particular, ptr must not point
// to memory in the data or bss sections, which is partially enforced.
// For objects with a malloc header, ptr should point mallocHeaderSize bytes
// past the base; otherwise, ptr should point to the base of the heap object.
// In other words, ptr should be the same pointer that was returned by mallocgc.
// In addition, the caller must know that ptr's object has no specials, such
// as might have been created by a call to SetFinalizer or AddCleanup.
// (Internally, the runtime deals appropriately with internally-created
// specials, such as specials for memory profiling).
// If the size of ptr's object is less than 16 bytes or greater than
// 32KiB - gc.MallocHeaderSize bytes, freegc is currently a no-op. It must only
// be called in alloc-safe places. It currently throws if noscan is false
// (support for which is implemented in a later CL in our stack).
// Note that freegc accepts an unsafe.Pointer and hence keeps the pointer
// alive. It therefore could be a pessimization in some cases (such
// as a long-lived function) if the caller does not call freegc before
// or roughly when the liveness analysis of the compiler
// would otherwise have determined ptr's object is reclaimable by the GC.
function freegc_inner(ptr: unsafe::Pointer, mutable size: uintptr, noscan: boolean) -> boolean {
    if not RUNTIME_FREEGC_ENABLED_inner or not reusable_size(size) {
        return false
    }
    if SIZE_SPECIALIZED_MALLOC_ENABLED_inner and not noscan {
        return false
    }
    if ptr == nil {
        throw("freegc nil")
    }
    let mutable mp = acquirem_inner()
    if mp.mallocing != 0 {
        throw("freegc deadlock")
    }
    if mp.gsignal == getg_inner() {
        throw("freegc during signal")
    }
    mp.mallocing = 1
    if mp.curg.stack.lo <= ptr as uintptr and ptr as uintptr < mp.curg.stack.hi {
        mp.mallocing = 0
        releasem_inner(mp)
        return false
    }
    if DOUBLE_CHECK_REUSABLE {
        let mutable span = span_of(ptr as uintptr)
        if span == nil {
            throw("nextReusable: nil span for pointer in free list")
        }
        {
            let state = span.state.get()
            if state != M_SPAN_IN_USE {
                throw("nextReusable: span is not in use")
            }
        }
    }
    if debug.clobberfree != 0 {
        clobberfree_inner(ptr, size)
    }
    let mutable c = get_m_cache(mp)
    if c == nil {
        throw("freegc called without a P or outside bootstrapping")
    }
    let mutable v = ptr as uintptr
    if not noscan and not heap_bits_in_span(size) {
        v -= MALLOC_HEADER_SIZE
        size += MALLOC_HEADER_SIZE
    }
    let mutable sizeclass: uint8 = 0
    if size <= gc_pkg::SMALL_SIZE_MAX - 8 {
        sizeclass = gc_pkg::size_to_size_class8[div_round_up(size, gc_pkg::SMALL_SIZE_DIV)]
    } else {
        sizeclass = gc_pkg::size_to_size_class128[div_round_up(size - gc_pkg::SMALL_SIZE_MAX, gc_pkg::LARGE_SIZE_DIV)]
    }
    let spc = make_span_class(sizeclass, noscan)
    let mutable s = c.alloc[spc]
    if DEBUG_REUSABLE_LOG {
        if s.base() <= v as uintptr and v as uintptr < s.limit {
            println("freegc [in mcache]:", v as uintptr as hex, "sweepgen:", mheap_.sweepgen, "writeBarrier.enabled:", write_barrier.enabled)
        } else {
            println("freegc [NOT in mcache]:", v as uintptr as hex, "sweepgen:", mheap_.sweepgen, "writeBarrier.enabled:", write_barrier.enabled)
        }
    }
    if noscan {
        c.add_reusable_noscan(spc, v as uintptr)
    } else {
        throw("freegc called for object with pointers, not yet implemented")
    }
    mp.mallocing = 0
    releasem_inner(mp)
    return true
}

// Mcache.next_reusable_no_scan returns the next reusable object for a noscan span,
// or 0 if no reusable object is found.
function (mutable c: &Mcache).next_reusable_no_scan(mutable s: &Mspan, spc: SpanClass) -> (Gclinkptr, &Mspan) {
    if not RUNTIME_FREEGC_ENABLED_inner {
        return (0, s)
    }
    let v = c.reusable_noscan[spc]
    if v == 0 {
        return (0, s)
    }
    c.reusable_noscan[spc] = v.ptr().next
    if DEBUG_REUSABLE_LOG {
        println("reusing from ptr free list:", v as hex, "sweepgen:", mheap_.sweepgen, "writeBarrier.enabled:", write_barrier.enabled)
    }
    if DOUBLE_CHECK_REUSABLE {
        double_check_next_reusable(v)
    }
    if not write_barrier.enabled {
        return (v, nil)
    }
    if s.base() <= v as uintptr and v as uintptr < s.limit {
        return (v, s)
    }
    let span = span_of(v as uintptr)
    if span == nil {
        throw("nextReusableNoScan: nil span for pointer in reusable object free list")
    }
    return (v, span)
}

//x:linkname double_check_next_reusable runtime.doubleCheckNextReusable
// double_check_next_reusable checks some invariants.
// TODO(thepudds): will probably delete some of this. Can mostly be ignored for review.
function double_check_next_reusable(v: Gclinkptr) {
    let (_, mutable span, obj_index) = find_object(v as uintptr, 0, 0)
    if span == nil {
        throw("nextReusable: nil span for pointer in free list")
    }
    {
        let state = span.state.get()
        if state != M_SPAN_IN_USE {
            throw("nextReusable: span is not in use")
        }
    }
    if v as uintptr < span.base() or v as uintptr >= span.limit {
        throw("nextReusable: span is not in range")
    }
    if span.obj_base(v as uintptr) != v as uintptr {
        print("nextReusable: v=", v as hex, " base=", span.obj_base(v as uintptr) as hex, "\n")
        throw("nextReusable: v is non-base-address for object found on pointer free list")
    }
    if span.is_free(obj_index) {
        throw("nextReusable: pointer on free list is free")
    }
    const DEBUG_REUSABLE_ENSURE_SWEPT = false
    if DEBUG_REUSABLE_ENSURE_SWEPT {
        span.ensure_swept()
        if span.is_free(obj_index) {
            throw("nextReusable: pointer on free list is free after ensureSwept")
        }
    }
}

//x:linkname reusable_size runtime.reusableSize
// reusable_size reports if size is a currently supported size for a reusable object.
function reusable_size(size: uintptr) -> boolean {
    if size < MAX_TINY_SIZE or size > MAX_SMALL_SIZE - MALLOC_HEADER_SIZE {
        return false
    }
    return true
}

//x:linkname memclr_no_heap_pointers_chunked runtime.memclrNoHeapPointersChunked
// memclr_no_heap_pointers_chunked repeatedly calls memclrNoHeapPointers
// on chunks of the buffer to be zeroed, with opportunities for preemption
// along the way.  memclrNoHeapPointers contains no safepoints and also
// cannot be preemptively scheduled, so this provides a still-efficient
// block copy that can also be preempted on a reasonable granularity.
// Use this with care; if the data being cleared is tagged to contain
// pointers, this allows the GC to run before it is all cleared.
function memclr_no_heap_pointers_chunked(size: uintptr, x: unsafe::Pointer) {
    let v = x as uintptr
    // got this from benchmarking. 128k is too small, 512k is too large.
    const CHUNK_BYTES = 256 * 1024
    let vsize = v + size
    {
        let mutable voff = v
        while voff < vsize {
            if getg_inner().preempt {
                goschedguarded()
            }
            let mutable n = vsize - voff
            if n > CHUNK_BYTES {
                n = CHUNK_BYTES
            }
            memclr_no_heap_pointers_inner(voff as unsafe::Pointer, n)
            voff = voff + CHUNK_BYTES
        }
    }
}

// implementation of new builtin
// compiler (both frontend and SSA backend) knows the signature
// of this function.
function newobject(typ: &Type) -> unsafe::Pointer {
    return mallocgc(typ.size_, typ, true)
}

//x:linkname maps_newobject internal/runtime/maps.newobject
function maps_newobject(typ: &Type) -> unsafe::Pointer {
    return newobject(typ)
}

// reflect_unsafe_new is meant for package reflect,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gitee.com/quant1x/gox
// - github.com/goccy/json
// - github.com/modern-go/reflect2
// - github.com/v2pro/plz
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname reflect_unsafe_new reflect.unsafe_New
function reflect_unsafe_new(typ: &Type) -> unsafe::Pointer {
    return mallocgc(typ.size_, typ, true)
}

//x:linkname reflectlite_unsafe_new internal/reflectlite.unsafe_New
function reflectlite_unsafe_new(typ: &Type) -> unsafe::Pointer {
    return mallocgc(typ.size_, typ, true)
}

// newarray allocates an array of n elements of type typ.
// newarray should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/RomiChan/protobuf
// - github.com/segmentio/encoding
// - github.com/ugorji/go/codec
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname newarray runtime.newarray
function newarray(typ: &Type, n: integer) -> unsafe::Pointer {
    if n == 1 {
        return mallocgc(typ.size_, typ, true)
    }
    let (mem, overflow) = math::mul_uintptr(typ.size_, n as uintptr)
    if overflow or mem > MAX_ALLOC or n < 0 {
        panic("runtime: allocation size out of range" as PlainError)
    }
    return mallocgc(mem, typ, true)
}

// reflect_unsafe_new_array is meant for package reflect,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gitee.com/quant1x/gox
// - github.com/bytedance/sonic
// - github.com/goccy/json
// - github.com/modern-go/reflect2
// - github.com/segmentio/encoding
// - github.com/segmentio/kafka-go
// - github.com/v2pro/plz
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname reflect_unsafe_new_array reflect.unsafe_NewArray
function reflect_unsafe_new_array(typ: &Type, n: integer) -> unsafe::Pointer {
    return newarray(typ, n)
}

//x:linkname maps_newarray internal/runtime/maps.newarray
function maps_newarray(typ: &Type, n: integer) -> unsafe::Pointer {
    return newarray(typ, n)
}

// profilealloc resets the current mcache's nextSample counter and
// records a memory profile sample.
// The caller must be non-preemptible and have a P.
function profilealloc(mp: &M_inner, x: unsafe::Pointer, size: uintptr) {
    let mutable c = get_m_cache(mp)
    if c == nil {
        throw("profilealloc called without a P or outside bootstrapping")
    }
    c.mem_prof_rate = mem_profile_rate
    c.next_sample = next_sample()
    m_prof_malloc(mp, x, size)
}

//x:linkname next_sample runtime.nextSample
// next_sample returns the next sampling point for heap profiling. The goal is
// to sample allocations on average every MemProfileRate bytes, but with a
// completely random distribution over the allocation timeline; this
// corresponds to a Poisson process with parameter MemProfileRate. In Poisson
// processes, the distance between two samples follows the exponential
// distribution (exp(MemProfileRate)), so the best return value is a random
// number taken from an exponential distribution whose mean is MemProfileRate.
function next_sample() -> int64 {
    if mem_profile_rate == 0 {
        return math::MAX_INT64
    }
    if mem_profile_rate == 1 {
        return 0
    }
    return fastexprand(mem_profile_rate) as int64
}

// fastexprand returns a random number from an exponential distribution with
// the specified mean.
function fastexprand(mutable mean: integer) -> int32 {
    when {
        mean > 0x7000000 => {
            mean = 0x7000000
        }
        mean == 0 => {
            return 0
        }
    }
    // Take a random sample of the exponential distribution exp(-mean*x).
    // The probability distribution function is mean*exp(-mean*x), so the CDF is
    // p = 1 - exp(-mean*x), so
    // q = 1 - p == exp(-mean*x)
    // log_e(q) = -mean*x
    // -log_e(q)/mean = x
    // x = -log_e(q) * mean
    // x = log_2(q) * (-log_e(2)) * mean    ; Using log_2 for efficiency
    const RANDOM_BIT_COUNT = 26
    let q = cheaprandn(1 << RANDOM_BIT_COUNT) + 1
    let mutable qlog = fastlog2_inner(q as float) - RANDOM_BIT_COUNT
    if qlog > 0 {
        qlog = 0
    }
    const MINUS_LOG2 = -0.6931471805599453
    return ((qlog * (MINUS_LOG2 * (mean as float))) as int32) + 1
}

struct PersistentAlloc {
    base: &NotInHeap,
    off: uintptr,
}

//x:linkname global_alloc runtime.globalAlloc
let mutable global_alloc: struct { mutex: Mutex_inner, persistent_alloc: PersistentAlloc }

// PERSISTENT_CHUNK_SIZE is the number of bytes we allocate when we grow
// a persistentAlloc.
const PERSISTENT_CHUNK_SIZE = 256 << 10

//x:linkname persistent_chunks runtime.persistentChunks
// persistent_chunks is a list of all the persistent chunks we have
// allocated. The list is maintained through the first word in the
// persistent chunk. This is updated atomically.
let mutable persistent_chunks: &NotInHeap

// Wrapper around sysAlloc that can allocate small chunks.
// There is no associated free operation.
// Intended for things like function/type/debug-related persistent data.
// If align is 0, uses default align (currently 8).
// The returned memory will be zeroed.
// sysStat must be non-nil.
// Consider marking persistentalloc'd types not in heap by embedding
// internal/runtime/sys.NotInHeap.
// nosplit because it is used during write barriers and must not be preempted.
//x:nosplit
function persistentalloc(size: uintptr, align: uintptr, sys_stat: &SysMemStat) -> unsafe::Pointer {
    let mutable p: &NotInHeap = nil
    systemstack(function() {
        p = persistentalloc1(size, align, sys_stat)
    })
    return p as unsafe::Pointer
}

// Must run on system stack because stack growth can (re)invoke it.
// See issue 9174.
//x:systemstack
function persistentalloc1(size: uintptr, mutable align: uintptr, mutable sys_stat: &SysMemStat) -> &NotInHeap {
    const MAX_BLOCK = 64 << 10
    if size == 0 {
        throw("persistentalloc: size == 0")
    }
    if align != 0 {
        if align & (align - 1) != 0 {
            throw("persistentalloc: align is not a power of 2")
        }
        if align > PAGE_SIZE_inner_2 {
            throw("persistentalloc: align is too large")
        }
    } else {
        align = 8
    }
    if size >= MAX_BLOCK {
        return sys_alloc(size, sys_stat, "immortal metadata") as &NotInHeap
    }
    let mp = acquirem_inner()
    let mutable persistent: &PersistentAlloc = nil
    if mp != nil and mp.p != 0 {
        persistent = &mp.p.ptr().palloc
    } else {
        lock_inner(&global_alloc.mutex)
        persistent = &global_alloc.persistent_alloc
    }
    persistent.off = align_up_inner(persistent.off, align)
    if persistent.off + size > PERSISTENT_CHUNK_SIZE or persistent.base == nil {
        persistent.base = sys_alloc(PERSISTENT_CHUNK_SIZE, &memstats.other_sys, "immortal metadata") as &NotInHeap
        if persistent.base == nil {
            if persistent == &global_alloc.persistent_alloc {
                unlock_inner(&global_alloc.mutex)
            }
            throw("runtime: cannot allocate memory")
        }
        loop {
            let chunks = persistent_chunks as unsafe::Pointer as uintptr
            *(persistent.base as unsafe::Pointer as &uintptr) = chunks
            if atomic::casuintptr((&persistent_chunks) as unsafe::Pointer as &uintptr, chunks, persistent.base as unsafe::Pointer as uintptr) {
                break
            }
        }
        persistent.off = align_up_inner(goarch::PTR_SIZE, align)
    }
    let p = persistent.base.add(persistent.off)
    persistent.off += size
    releasem_inner(mp)
    if persistent == &global_alloc.persistent_alloc {
        unlock_inner(&global_alloc.mutex)
    }
    if sys_stat != &memstats.other_sys {
        sys_stat.add(size as int64)
        memstats.other_sys.add(-(size as int64))
    }
    return p
}

//x:linkname in_persistent_alloc runtime.inPersistentAlloc
// in_persistent_alloc reports whether p points to memory allocated by
// persistentalloc. This must be nosplit because it is called by the
// cgo checker code, which is called by the write barrier code.
//x:nosplit
function in_persistent_alloc(p: uintptr) -> boolean {
    let mutable chunk = atomic::loaduintptr((&persistent_chunks) as unsafe::Pointer as &uintptr)
    while chunk != 0 {
        if p >= chunk and p < chunk + PERSISTENT_CHUNK_SIZE {
            return true
        }
        chunk = *(chunk as unsafe::Pointer as &uintptr)
    }
    return false
}

// LinearAlloc is a simple linear allocator that pre-reserves a region
// of memory and then optionally maps that region into the Ready state
// as needed.
// The caller is responsible for locking.
struct LinearAlloc {
    next: uintptr,
    mapped: uintptr,
    end: uintptr,
    map_memory: boolean,
}

function (mutable l: &LinearAlloc).init(base: uintptr, mutable size: uintptr, map_memory: boolean) {
    if base + size < base {
        size -= 1
    }
    (l.next, l.mapped) = (base, base)
    l.end = base + size
    l.map_memory = map_memory
}

function (mutable l: &LinearAlloc).alloc(size: uintptr, align: uintptr, sys_stat: &SysMemStat, vma_name: string) -> unsafe::Pointer {
    let p = align_up_inner(l.next, align)
    if p + size > l.end {
        return nil
    }
    l.next = p + size
    {
        let p_end = align_up_inner(l.next - 1, phys_page_size_inner)
        if p_end > l.mapped {
            if l.map_memory {
                let n = p_end - l.mapped
                sys_map(l.mapped as unsafe::Pointer, n, sys_stat, vma_name)
                sys_used(l.mapped as unsafe::Pointer, n, n)
            }
            l.mapped = p_end
        }
    }
    return p as unsafe::Pointer
}

// NotInHeap is off-heap memory allocated by a lower-level allocator
// like sysAlloc or persistentAlloc.
// In general, it's better to use real types which embed
// internal/runtime/sys.NotInHeap, but this serves as a generic type
// for situations where that isn't possible (like in the allocators).
// TODO: Use this as the return type of sysAlloc, persistentAlloc, etc?
struct NotInHeap {
    _: sys::NotInHeap,
}

function (p: &NotInHeap).add(bytes: uintptr) -> &NotInHeap {
    return ((p as unsafe::Pointer as uintptr) + bytes) as unsafe::Pointer as &NotInHeap
}

//x:linkname red_zone_size runtime.redZoneSize
// red_zone_size computes the size of the redzone for a given allocation.
// Refer to the implementation of the compiler-rt.
function red_zone_size(user_size: uintptr) -> uintptr {
    when {
        user_size <= 64 - 16 => {
            return 16 << 0
        }
        user_size <= 128 - 32 => {
            return 16 << 1
        }
        user_size <= 512 - 64 => {
            return 16 << 2
        }
        user_size <= 4096 - 128 => {
            return 16 << 3
        }
        user_size <= (1 << 14) - 256 => {
            return 16 << 4
        }
        user_size <= (1 << 15) - 512 => {
            return 16 << 5
        }
        user_size <= (1 << 16) - 1024 => {
            return 16 << 6
        }
        _ => {
            return 16 << 7
        }
    }
}

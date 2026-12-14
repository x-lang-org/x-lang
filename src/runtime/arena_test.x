// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/arena_test.go
module runtime_test

import internal.goarch
import internal.runtime.atomic
import reflect
import runtime as .
import runtime.debug
import testing
import time
import unsafe

struct SmallScalar {
    export x: uintptr,
}

struct SmallPointer {
    export x: &SmallPointer,
}

struct SmallPointerMix {
    export a: &SmallPointer,
    export b: byte,
    export c: &SmallPointer,
    export d: [byte; 11],
}

type MediumScalarEven = [byte; 8192]

type MediumScalarOdd = [byte; 3321]

type MediumPointerEven = [&SmallPointer; 1024]

type MediumPointerOdd = [&SmallPointer; 1023]

type LargeScalar = [byte; user_arena_chunk_bytes + 1]

type LargePointer = [&SmallPointer; user_arena_chunk_bytes / unsafe::sizeof(&SmallPointer {}) + 1]

//go:linkname test_user_arena runtime.TestUserArena
export function test_user_arena(mutable t: &testing::T) {
    if clobberfree() {
        t.skip("triggers SEGV with GODEBUG=clobberfree=1")
    }
    defer gomaxprocs(gomaxprocs(2))
    t.run("Alloc", function(mutable t: &testing::T) {
        let ss = &SmallScalar { x: 5 }
        run_sub_test_user_arena_new(t, ss, true)
        let sp = &SmallPointer { x: &SmallPointer {} }
        run_sub_test_user_arena_new(t, sp, true)
        let spm = &SmallPointerMix { a: sp, b: 5, c: nil, d: ([byte; 11]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 } }
        run_sub_test_user_arena_new(t, spm, true)
        let mutable mse = &MediumScalarEven::zero()
        for i in 0..<mse.length() {
            mse[i] = 121
        }
        run_sub_test_user_arena_new(t, mse, true)
        let mutable mso = &MediumScalarOdd::zero()
        for i in 0..<mso.length() {
            mso[i] = 122
        }
        run_sub_test_user_arena_new(t, mso, true)
        let mutable mpe = &MediumPointerEven::zero()
        for i in 0..<mpe.length() {
            mpe[i] = sp
        }
        run_sub_test_user_arena_new(t, mpe, true)
        let mutable mpo = &MediumPointerOdd::zero()
        for i in 0..<mpo.length() {
            mpo[i] = sp
        }
        run_sub_test_user_arena_new(t, mpo, true)
        let mutable ls = &LargeScalar::zero()
        for i in ls {
            ls[i] = 123
        }
        run_sub_test_user_arena_new(t, ls, false)
        let mutable lp = &LargePointer::zero()
        for i in lp {
            lp[i] = sp
        }
        run_sub_test_user_arena_new(t, lp, false)
        let mutable sss = ([SmallScalar])::with_length(25)
        for i in 0..<sss.length() {
            sss[i] = SmallScalar { x: 12 }
        }
        run_sub_test_user_arena_slice(t, sss, true)
        let mutable mpos = ([MediumPointerOdd])::with_length(5)
        for i in 0..<mpos.length() {
            mpos[i] = *mpo
        }
        run_sub_test_user_arena_slice(t, mpos, true)
        let mutable sps = ([SmallPointer])::with_length(user_arena_chunk_bytes / unsafe::sizeof(SmallPointer {}) + 1)
        for i in 0..<sps.length() {
            sps[i] = *sp
        }
        run_sub_test_user_arena_slice(t, sps, false)
        t.run("struct{}", function(mutable t: &testing::T) {
            let arena = new_user_arena()
            let mutable x: any = nil
            x = nil as &struct {}
            arena.new(&x)
            {
                let v = assert_as<&struct {}>(x) as unsafe::Pointer
                if v != zero_base {
                    t.errorf("expected zero-sized type to be allocated as zerobase: got %x, want %x", v, zero_base)
                }
            }
            arena.free()
        })
        t.run("[]struct{}", function(mutable t: &testing::T) {
            let arena = new_user_arena()
            let mutable sl: [struct {}] = nil
            arena.slice(&sl, 10)
            {
                let v = (&sl[0]) as unsafe::Pointer
                if v != zero_base {
                    t.errorf("expected zero-sized type to be allocated as zerobase: got %x, want %x", v, zero_base)
                }
            }
            arena.free()
        })
        t.run("[]int (cap 0)", function(mutable t: &testing::T) {
            let arena = new_user_arena()
            let mutable sl: [integer] = nil
            arena.slice(&sl, 0)
            if sl.length() != 0 {
                t.errorf("expected requested zero-sized slice to still have zero length: got %x, want 0", sl.length())
            }
            arena.free()
        })
    })
    gc()
    {
        let n = global_waiting_arena_chunks()
        if n != 0 {
            t.errorf("expected zero waiting arena chunks, found %d", n)
        }
    }
}

function run_sub_test_user_arena_new<S: Comparable>(mutable t: &testing::T, value: &S, parallel: boolean) {
    t.run(reflect::type_of(value).elem().name(), function(mutable t: &testing::T) {
        if parallel {
            t.parallel()
        }
        let mutable n = (user_arena_chunk_bytes / unsafe::sizeof(*value)) as integer
        if n == 0 {
            n = 1
        }
        let arena = new_user_arena()
        let mutable arena_values = ([&S])::with_capacity(n)
        {
            let mutable j = 0
            while j < n {
                let mutable x: any = nil
                x = nil as &S
                arena.new(&x)
                let mutable s = assert_as<&S>(x)
                *s = *value
                arena_values = arena_values.appending(s)
                j += 1
            }
        }
        for s in arena_values {
            if *s != *value {
                t.errorf("failed integrity check: got %#v, want %#v", *s, *value)
            }
        }
        arena.free()
    })
}

function run_sub_test_user_arena_slice<S: Comparable>(mutable t: &testing::T, value: [S], parallel: boolean) {
    t.run("[]" + reflect::type_of(value).elem().name(), function(mutable t: &testing::T) {
        if parallel {
            t.parallel()
        }
        let mutable n = (user_arena_chunk_bytes / (unsafe::sizeof(*(&S::zero())) * (value.capacity() as uintptr))) as integer
        if n == 0 {
            n = 1
        }
        let arena = new_user_arena()
        let mutable arena_values = ([[S]])::with_capacity(n)
        {
            let mutable j = 0
            while j < n {
                let mutable sl: [S] = nil
                arena.slice(&sl, value.capacity())
                sl.copy_from(value)
                arena_values = arena_values.appending(sl)
                j += 1
            }
        }
        for sl in arena_values {
            for i in 0..<sl.length() {
                let got = sl[i]
                let want = value[i]
                if got != want {
                    t.errorf("failed integrity check: got %#v, want %#v at index %d", got, want, i)
                }
            }
        }
        arena.free()
    })
}

//go:linkname test_user_arena_liveness runtime.TestUserArenaLiveness
export function test_user_arena_liveness(mutable t: &testing::T) {
    if clobberfree() {
        t.skip("triggers SEGV with GODEBUG=clobberfree=1")
    }
    t.run("Free", function(t: &testing::T) {
        test_user_arena_liveness_inner(t, false)
    })
    t.run("Finalizer", function(t: &testing::T) {
        test_user_arena_liveness_inner(t, true)
    })
}

//go:linkname test_user_arena_liveness_inner runtime.testUserArenaLiveness
function test_user_arena_liveness_inner(mutable t: &testing::T, use_arena_finalizer: boolean) {
    defer debug::set_gc_percent(debug::set_gc_percent(-1))
    gc()
    gc()
    let mutable arena = new_user_arena()
    {
        let mutable i = 0
        while i < 3 {
            let mutable x: any = nil
            x = nil as &MediumPointerOdd
            arena.new(&x)
            i += 1
        }
    }
    let mutable x: any = nil
    x = nil as &SmallPointerMix
    arena.new(&x)
    let mutable v = assert_as<&SmallPointerMix>(x)
    let mutable safe_to_finalize = atomic::Bool {}
    let mutable finalized = atomic::Bool {}
    v.c = &SmallPointer {}
    set_finalizer(v.c, function(_: &SmallPointer) {
        if not safe_to_finalize.load() {
            t.error("finalized arena-referenced object unexpectedly")
        }
        finalized.store(true)
    })
    gc()
    gc()
    {
        let mutable i = 0
        while i < (user_arena_chunk_bytes / unsafe::sizeof(MediumScalarEven::zero())) as integer {
            let mutable x: any = nil
            x = nil as &MediumScalarEven
            arena.new(&x)
            i += 1
        }
    }
    gc()
    gc()
    v = nil
    safe_to_finalize.store(true)
    if use_arena_finalizer {
        arena = nil
        gc()
        gc()
        if not block_until_empty_finalizer_queue((2 * time::SECOND) as int64) {
            t.fatal("finalizer queue was never emptied")
        }
    } else {
        arena.free()
    }
    gc()
    gc()
    if not block_until_empty_finalizer_queue((2 * time::SECOND) as int64) {
        t.fatal("finalizer queue was never emptied")
    }
    if not finalized.load() {
        t.error("expected arena-referenced object to be finalized")
    }
}

//go:linkname test_user_arena_clears_pointer_bits runtime.TestUserArenaClearsPointerBits
export function test_user_arena_clears_pointer_bits(mutable t: &testing::T) {
    if clobberfree() {
        t.skip("triggers SEGV with GODEBUG=clobberfree=1")
    }
    let mutable x = &([byte; 8 << 20])::zero()
    let xp = (&x[124]) as unsafe::Pointer as uintptr
    let mutable finalized = atomic::Bool {}
    set_finalizer(x, function(_: &[byte; 8 << 20]) {
        finalized.store(true)
    })
    let mutable a = new_user_arena()
    {
        let mutable i = 0
        while i < (user_arena_chunk_bytes / goarch::PTR_SIZE * 3) as integer {
            let mutable x: any = nil
            x = nil as &SmallPointer
            a.new(&x)
            i += 1
        }
    }
    a.free()
    gc()
    gc()
    a = new_user_arena()
    {
        let mutable i = 0
        while i < (user_arena_chunk_bytes / goarch::PTR_SIZE * 2) as integer {
            let mutable x: any = nil
            x = nil as &SmallScalar
            a.new(&x)
            let mutable v = assert_as<&SmallScalar>(x)
            *v = SmallScalar { x: xp }
            i += 1
        }
    }
    keep_alive(x)
    x = nil
    gc()
    gc()
    if not block_until_empty_finalizer_queue((2 * time::SECOND) as int64) {
        t.fatal("finalizer queue was never emptied")
    }
    if not finalized.load() {
        t.fatal("heap allocation kept alive through non-pointer reference")
    }
    a.free()
    gc()
    gc()
}

//go:linkname test_user_arena_clone_string runtime.TestUserArenaCloneString
export function test_user_arena_clone_string(mutable t: &testing::T) {
    let a = new_user_arena()
    let s = "abcdefghij"
    let mutable b: [byte] = nil
    a.slice(&b, s.length())
    b.copy_from(s)
    let as = unsafe::string(&b[0], b.length())
    let as_copy = user_arena_clone(as)
    if unsafe::string_data(as) == unsafe::string_data(as_copy) {
        t.error("Clone did not make a copy")
    }
    let sub_as = as[1..<3]
    let sub_as_copy = user_arena_clone(sub_as)
    if unsafe::string_data(sub_as) == unsafe::string_data(sub_as_copy) {
        t.error("Clone did not make a copy")
    }
    if sub_as.length() != sub_as_copy.length() {
        t.errorf("Clone made an incorrect copy (bad length): %d -> %d", sub_as.length(), sub_as_copy.length())
    } else {
        for (i, _) in sub_as {
            if sub_as[i] != sub_as_copy[i] {
                t.errorf("Clone made an incorrect copy (data at index %d): %d -> %d", i, sub_as[i], sub_as[i])
            }
        }
    }
    let double_as = as + as
    let double_as_copy = user_arena_clone(double_as)
    if unsafe::string_data(double_as) != unsafe::string_data(double_as_copy) {
        t.error("Clone should not have made a copy")
    }
    let s_copy = user_arena_clone(s)
    if unsafe::string_data(s) != unsafe::string_data(s_copy) {
        t.error("Clone should not have made a copy")
    }
    a.free()
}

//go:linkname test_user_arena_clone_pointer runtime.TestUserArenaClonePointer
export function test_user_arena_clone_pointer(mutable t: &testing::T) {
    let a = new_user_arena()
    let x = escape(&SmallScalar {})
    let x_copy = user_arena_clone(x)
    if x as unsafe::Pointer != x_copy as unsafe::Pointer {
        t.errorf("Clone should not have made a copy: %#v -> %#v", x, x_copy)
    }
    let mutable i: any = nil
    i = nil as &SmallScalar
    a.new(&i)
    let x_arena = assert_as<&SmallScalar>(i)
    let x_arena_copy = user_arena_clone(x_arena)
    if x_arena as unsafe::Pointer == x_arena_copy as unsafe::Pointer {
        t.errorf("Clone should have made a copy: %#v -> %#v", x_arena, x_arena_copy)
    }
    if *x_arena != *x_arena_copy {
        t.errorf("Clone made an incorrect copy copy: %#v -> %#v", *x_arena, *x_arena_copy)
    }
    a.free()
}

//go:linkname test_user_arena_clone_slice runtime.TestUserArenaCloneSlice
export function test_user_arena_clone_slice(mutable t: &testing::T) {
    let a = new_user_arena()
    let s = "klmnopqrstuv"
    let mutable b: [byte] = nil
    a.slice(&b, s.length())
    b.copy_from(s)
    let mutable b_copy = user_arena_clone(b)
    if (&b[0]) as unsafe::Pointer == (&b_copy[0]) as unsafe::Pointer {
        t.errorf("Clone did not make a copy: %#v -> %#v", b, b_copy)
    }
    if b.length() != b_copy.length() {
        t.errorf("Clone made an incorrect copy (bad length): %d -> %d", b.length(), b_copy.length())
    } else {
        for i in 0..<b.length() {
            if b[i] != b_copy[i] {
                t.errorf("Clone made an incorrect copy (data at index %d): %d -> %d", i, b[i], b_copy[i])
            }
        }
    }
    let mutable b_sub = b[1..<3]
    let mutable b_sub_copy = user_arena_clone(b_sub)
    if (&b_sub[0]) as unsafe::Pointer == (&b_sub_copy[0]) as unsafe::Pointer {
        t.errorf("Clone did not make a copy: %#v -> %#v", b_sub, b_sub_copy)
    }
    if b_sub.length() != b_sub_copy.length() {
        t.errorf("Clone made an incorrect copy (bad length): %d -> %d", b_sub.length(), b_sub_copy.length())
    } else {
        for i in 0..<b_sub.length() {
            if b_sub[i] != b_sub_copy[i] {
                t.errorf("Clone made an incorrect copy (data at index %d): %d -> %d", i, b_sub[i], b_sub_copy[i])
            }
        }
    }
    let mutable b_not_arena = ([byte])::with_length(s.length())
    b_not_arena.copy_from(s)
    let mutable b_not_arena_copy = user_arena_clone(b_not_arena)
    if (&b_not_arena[0]) as unsafe::Pointer != (&b_not_arena_copy[0]) as unsafe::Pointer {
        t.error("Clone should not have made a copy")
    }
    a.free()
}

//go:linkname test_user_arena_clone_panic runtime.TestUserArenaClonePanic
export function test_user_arena_clone_panic(mutable t: &testing::T) {
    let mutable s: string = ""
    function() {
        let x = SmallScalar { x: 2 }
        defer function() {
            {
                let v = recover()
                if v != nil {
                    s = assert_as<string>(v)
                }
            }
        }()
        user_arena_clone(x)
    }()
    if s == "" {
        t.errorf("expected panic from Clone")
    }
}

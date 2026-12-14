module std.sync.atomic_test

import std.sync.atomic
import testing

export function test_atomic_ops(t: &testing::T) {
    let mutable a32 = atomic::Int32 {}
    a32.store(10)
    if a32.add(5) != 15 or a32.load() != 15 {
        t.Errorf("Int32 add/load failed")
    }
    if not a32.compare_and_swap(15, 42) or a32.swap(7) != 42 or a32.load() != 7 {
        t.Errorf("Int32 cas/swap failed")
    }

    let mutable u32 = atomic::Uint32 {}
    u32.store(0x0f)
    _ = u32.and(0x03)
    _ = u32.or(0x10)
    if u32.load() != 0x13 {
        t.Errorf("Uint32 and/or = %x, want 0x13", u32.load())
    }

    let mutable i64 = atomic::Int64 {}
    i64.store(100)
    if i64.add(-25) != 75 {
        t.Errorf("Int64 add failed")
    }

    let mutable b = atomic::Bool {}
    if b.load() or not b.compare_and_swap(false, true) or not b.load() {
        t.Errorf("atomic::Bool failed")
    }

    let mutable val = 555
    let mutable p = atomic::Pointer<integer> {}
    p.store(&val)
    let loaded = p.load()
    if loaded == nil or *loaded != 555 {
        t.Errorf("atomic::Pointer failed")
    }
}

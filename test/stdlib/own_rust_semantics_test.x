import amdgpu
import bytes
import coll2x
import collections
import f16x
import layoutx
import loongarch32
import loongv
import miscx
import net3x
import plat3x
import powerpc
import s390x
import str2x
import testing

function main() {
    // loongarch32 / loongv software architectural state
    loongarch32.csrwr(42, 3)
    testing.equal(loongarch32.csrrd(3), 42)
    testing.equal(loongarch32.cpucfg(0), 1)
    loongarch32.iocsrwr_w(7, 0x11223344)
    testing.equal(loongarch32.iocsrrd_w(7), 0x11223344)
    testing.equal(loongarch32.iocsrrd_h(7), 0x3344)
    testing.equal(loongarch32.movfcsr2gr(0), 0)
    loongarch32.movgr2fcsr(0, 5)
    testing.equal(loongarch32.movfcsr2gr(0), 5)
    let (lo_t, lo_id) = loongv.rdtimel_w()
    testing.equal(lo_id, 0)
    let (hi_t, hi_id) = loongv.rdtimeh_w()
    testing.equal(hi_id, 0)
    loongv.syscall(9)
    testing.equal(loongv.syscall_last(), 9)

    // layoutx overflow / extend / align_to
    let l = layoutx.from_size_align_unchecked(16, 32)
    when layoutx.align_to(l, 64) is {
        Result.ok(value: ap) => {
            let (al, off) = ap
            testing.equal(off, 16)
            testing.equal(al.align, 64)
        }
        Result.error(problem: _) => { testing.fail("align_to failed") }
    }
    when layoutx.from_size_align(16, 3) is {
        Result.ok(value: _) => { testing.fail("invalid alignment accepted") }
        Result.error(problem: _) => { }
    }
    when layoutx.extend(Layout(size: 3, align: 1), Layout(size: 5, align: 4)) is {
        Result.ok(value: pair) => {
            let (ext_layout, ext_offset) = pair
            testing.equal(ext_offset, 4)
            testing.equal(layoutx.size(ext_layout), 9)
        }
        Result.error(problem: _) => { testing.fail("extend failed") }
    }

    // str2x lossy utf8 conversion + reserve validation
    let bad = FromUtf8Error(data: bytes.from_string("a"), valid_up_to: 1)
    testing.equal(str2x.from_utf8_error_into_utf8_lossy(bad), "a")
    str2x.string_reserve("abc", 4)

    // miscx checked/overflowing step + cfg
    when miscx.step_forward_checked(9223372036854775807, 1) is {
        Option.some(value: _) => { testing.fail("overflow expected") }
        Option.none => { }
    }
    let (wrap_v, overflowed) = miscx.step_forward_overflowing(9223372036854775807, 1)
    testing.is_true(overflowed)
    testing.equal(wrap_v, -9223372036854775807 - 1)

    // coll2x deque iterator / heap refresh / try reserve
    let d = collections.deque_from_list([1, 2, 3])
    when coll2x.deque_try_reserve(d, -1) is {
        Result.ok(value: _) => { testing.fail("negative reserve accepted") }
        Result.error(problem: _) => { }
    }
    let heap = collections.priority_queue()
    collections.priority_queue_push(heap, 1)
    collections.priority_queue_push(heap, 9)
    collections.priority_queue_push(heap, 5)
    coll2x.heap_peekmut_refresh(BinaryHeapPeekMut(items: heap.items))
    testing.equal(heap.items[0], 9)

    // plat3x cstring raw pointer + osstring reserve validation
    let cs = cstr_normalized("abc")
    let p = plat3x.cstr_as_ptr(cs)
    testing.is_true(p != 0)
    let back = plat3x.cstr_from_raw(p)
    when bytes.to_string(back) is {
        Result.ok(value: text) => {
            testing.is_true(text.length() >= 4)
            testing.equal(bytes.length(back), 4)
        }
        Result.error(problem: _) => { testing.fail("cstr_from_raw failed") }
    }
    plat3x.osstring_reserve(bytes.from_string("x"), 2)

    // s390x aggregates and unpack
    testing.equal(s390x.vec_all_nge([1, 2], [2, 3]), 1)
    testing.equal(s390x.vec_all_nge([2, 2], [1, 3]), 0)
    testing.equal(s390x.vec_any_nlt([5, 2], [1, 3]), 1)
    let unp = s390x.vec_unpackh([0x8000, 1, 0, 0, 0, 0, 0, 0])
    testing.equal(unp[0], 0xFFFF8000)
    testing.equal(unp[1], 1)
    let sld = s390x.vec_sld([1, 2, 3, 4], [5, 6, 7, 8], 4)
    testing.equal(sld[3], 5)

    // powerpc packed compare/merge/pack
    testing.is_true(powerpc.vec_all_lt([1, 2], [3, 4]))
    testing.is_false(powerpc.vec_all_lt([1, 5], [3, 4]))
    let sh = powerpc.vec_mergeh([1, 2, 3, 4], [10, 20, 30, 40])
    testing.equal(sh[0], 1)
    testing.equal(sh[1], 10)

    // amdgpu coordinates + wave reduction
    testing.equal(amdgpu.workgroup_id_y(1, 2, 3), 2)
    testing.equal(amdgpu.workgroup_id_z(1, 2, 3), 3)
    testing.equal(amdgpu.wave_reduce_add(0, [1, 2, 3]), 6)
    testing.equal(amdgpu.wave_reduce_max(0, [4, 9, 2]), 9)

    // f16x NaN propagation for minimum/maximum
    testing.is_true(f16x.is_nan(f16x.maximum(f16x.nan(), f16x.one())))
    testing.is_true(f16x.is_nan(f16x.minimum(f16x.one(), f16x.nan())))

    write_string("own_rust_semantics_test ok\n")
}

function cstr_normalized(text: string) -> CString {
    let out = bytes.new(0)
    bytes.append_bytes(out, bytes.from_string(text))
    bytes.append(out, 0)
    return out
}

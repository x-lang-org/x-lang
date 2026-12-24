import testing
import bytes
import zigdwarf
import zigdwarfdecl
import zigct
import zigbitcode
import zigast2
import zigast
import zigcompressapi
import zigcompressdecl
import zigcryptodecl

function zigct_max_value() -> integer {
    return 9223372036854775807
}

function zigct_min_value() -> integer {
    return -9223372036854775807 - 1
}

function main() {
    // DWARF declaration fix: LANG.UPC must be 0x12, EH.PE.omit must be 0xff.
    testing.equal(zigdwarf.LANG_UPC, 18)
    testing.equal(zigdwarfdecl.LANG_UPC, 18)
    testing.equal(zigdwarfdecl.LANG_UPC, zigdwarf.LANG_UPC)
    testing.equal(zigdwarf.TAG_UPC_SHARED_TYPE, 34661)
    testing.equal(zigdwarfdecl.EH_PE_OMIT, 255)
    testing.equal(zigdwarfdecl.AT__, 135)

    // zigct: builtin count matches the 64-name table and constant_p checks range.
    testing.equal(zigct.builtins().count, 64)
    testing.equal(zigct.helpers().count, 18)
    testing.is_true(zigct.constant_p(zigct_max_value()))
    testing.is_true(zigct.constant_p(zigct_min_value()))
    testing.is_true(zigct.constant_p(0))
    // X runtime integers are signed 64-bit, so out-of-range values cannot be
    // constructed here; the false branch is covered by the Lean model/tests.

    // zigct: elementwise rotates clamp to the shortest input.
    let fshl_short_b = zigct.elementwise_fshl([1, 2, 3], [0], [1])
    testing.equal(fshl_short_b.length(), 1)
    testing.equal(fshl_short_b[0], 2)
    let fshr_short_a = zigct.elementwise_fshr([0, 0, 0], [4], [1])
    testing.equal(fshr_short_a.length(), 1)
    testing.equal(fshr_short_a[0], 2)
    testing.equal(zigct.elementwise_fshl([1, 2], [], [0]).length(), 0)
    testing.equal(zigct.elementwise_fshr([1, 2], [3], []).length(), 0)
    let fshl_same = zigct.elementwise_fshl([1], [2], [0])
    testing.equal(fshl_same.length(), 1)
    testing.equal(fshl_same[0], 1)
    let fshr_same = zigct.elementwise_fshr([1], [2], [0])
    testing.equal(fshr_same.length(), 1)
    testing.equal(fshr_same[0], 2)

    // zigbitcode: width=1 VBR clamps to a progressing width of 2.
    testing.equal(zigbitcode.writer_bits_vbr(1, 1), 2)
    testing.equal(zigbitcode.writer_bits_vbr(1, 1), zigbitcode.writer_bits_vbr(2, 1))
    testing.equal(zigbitcode.writer_bits_vbr(1, 2), zigbitcode.writer_bits_vbr(2, 2))
    testing.equal(zigbitcode.writer_bits_vbr(0, 1), 2)
    let w1 = zigbitcode.writer_init()
    let w1_after = zigbitcode.writer_write_vbr(w1, 1, 1)
    testing.equal(w1_after.bit_count, zigbitcode.writer_bits_vbr(1, 1))
    let w2 = zigbitcode.writer_init()
    let w2_after = zigbitcode.writer_write_vbr(w2, 2, 1)
    testing.equal(w2_after.bit_count, zigbitcode.writer_bits_vbr(1, 2))

    // zigast2: no shadowed scan_span branches.
    testing.equal(zigast2.ast_builtincallparams("@foo(1)").tag, "builtin")
    testing.equal(zigast2.ast_fullswitch("switch (x) 0").tag, "keyword_switch")
    testing.equal(zigast2.ast_fullfnproto("fn f() void").tag, "keyword_fn")
    testing.equal(zigast2.ast_fullcontainerdecl("const S = struct").tag, "keyword_struct")
    testing.equal(zigast2.ast_blockstatements(open_brace() + " const x = 1; " + close_brace()).tag, "l_brace")

    // zigast: Zig number-literal digit class and exponent-float predicate.
    testing.is_true(zigast.parsedigit("0"))
    testing.is_true(zigast.parsedigit("_"))
    testing.is_true(zigast.parsedigit("A"))
    testing.is_true(zigast.parsedigit("f"))
    testing.is_false(zigast.parsedigit("e"))
    testing.is_false(zigast.parsedigit("P"))
    testing.is_false(zigast.parsedigit("+"))
    testing.is_true(zigast.parsedigit_float("0"))
    testing.is_true(zigast.parsedigit_float("e"))
    testing.is_false(zigast.parsedigit_float("+"))
    testing.is_false(zigast.parsedigit_float("."))

    // zigcompressapi: both gzip and zlib size counters wrap at 32 bits.
    let zlib_state = [2, 1, 4294967295]
    zigcompressapi.hasher_update(zlib_state, bytes.from_string("x"))
    testing.equal(zlib_state[2], 0)
    let gzip_state = [1, 0, 4294967295]
    zigcompressapi.hasher_update(gzip_state, bytes.from_string("x"))
    testing.equal(gzip_state[2], 0)
    let zlib_state2 = zigcompressapi.hasher_init(2)
    zigcompressapi.hasher_update(zlib_state2, bytes.from_string("abc"))
    testing.equal(zlib_state2[2], 3)

    // zigcompressdecl: derived scalar FLATE/ZSTD constants.
    testing.equal(zigcompressdecl.FLATE_HISTORY_LEN, 32768)
    testing.equal(zigcompressdecl.FLATE_MAX_WINDOW_LEN, 65536)
    testing.equal(zigcompressdecl.FLATE_MAX_WINDOW_LEN, zigcompressdecl.FLATE_HISTORY_LEN * 2)
    testing.equal(zigcompressdecl.FLATE_COMPRESS_REBASE_MIN_PRESERVE, 32768)
    testing.equal(zigcompressdecl.FLATE_COMPRESS_REBASE_RESERVED_CAPACITY, 262)
    testing.equal(zigcompressdecl.FLATE_COMPRESS_NULL_BIT, 32768)
    testing.equal(zigcompressdecl.FLATE_COMPRESS_OPTIONS_LEVEL_1, 1)
    testing.equal(zigcompressdecl.FLATE_COMPRESS_OPTIONS_LEVEL_9, 9)
    testing.equal(zigcompressdecl.ZSTD_TABLE_SIZE_MAX_LITERAL, 512)
    testing.equal(zigcompressdecl.ZSTD_TABLE_SIZE_MAX_MATCH, 512)
    testing.equal(zigcompressdecl.ZSTD_TABLE_SIZE_MAX_OFFSET, 256)
    testing.equal(zigcompressdecl.ZSTD_DECOMPRESS_FRAME_ZSTANDARD_MAGIC, 4247762216)
    testing.equal(zigcompressdecl.ZSTD_DECOMPRESS_FRAME_SKIPPABLE_MAGIC_MIN, 407710288)
    testing.equal(zigcompressdecl.ZSTD_DECOMPRESS_FRAME_SKIPPABLE_MAGIC_MAX, 407710303)

    // zigcryptodecl: capacity bits match 8 encoded bytes.
    testing.equal(zigcryptodecl.FF_UINT_ENCODED_BYTES, 8)
    testing.equal(zigcryptodecl.FF_UINT_CAPACITY_BITS, 64)
    testing.equal(zigcryptodecl.FF_UINT_CAPACITY_BITS,
        zigcryptodecl.FF_UINT_ENCODED_BYTES * 8)

    print("zigcompat fixes ok")
}

function open_brace() -> string {
    let mutable b = new_string_builder()
    b.append_char(123 as character)
    return b.to_string()
}

function close_brace() -> string {
    let mutable b = new_string_builder()
    b.append_char(125 as character)
    return b.to_string()
}

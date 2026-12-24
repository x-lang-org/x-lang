import bits
import buildinfo
import bytes
import limits
import riscv32
import riscv64
import rpc
import rpprof
import smtp
import testing
import zigdebug2

function main() {
    // riscv64 constant mask and signed saturating shift-left minimum.
    testing.equal(riscv64_XLEN_MASK, bits.mask(64), "riscv64 xlen mask is 2^64-1")
    testing.equal(riscv64_XLEN_MASK, -1, "riscv64 xlen mask bit pattern")
    testing.equal(riscv64.XLEN_MASK, riscv64_XLEN_MASK, "riscv64 qualified xlen mask")
    testing.equal(riscv32.XLEN_MASK, 4294967295, "riscv32 qualified xlen mask")
    testing.equal(riscv64.sat_shift_left(-1, 16, 16, true, false, true), 32768, "riscv64 negative sat shift min")
    testing.equal(riscv64.sat_shift_left(-9, 8, 8, true, false, true), 128, "riscv64 negative sat shift min 8")

    // riscv32 lane replacement preserves the other lanes and masks the lane.
    testing.equal(riscv32.put(0x11223344, 0xAA, 0, 8), 0x112233AA, "riscv32 put lane 0 preserves high lanes")
    testing.equal(riscv32.put(0x11223344, 0xAA, 1, 8), 0x1122AA44, "riscv32 put lane 1")
    testing.equal(riscv32.put(0x11223344, 0xBEEF, 1, 16), 0xBEEF3344, "riscv32 put lane 1 width 16")
    testing.equal(riscv32.put(0x11223344, 0x1FF, 1, 8), 0x1122FF44, "riscv32 put masks lane bits")
    testing.equal(riscv32.sat_shift_left(-1, 8, 8, true, false, true), 128, "riscv32 negative sat shift min")
    testing.equal(riscv32.sat_shift_left(1, 8, 8, true, false, true), 127, "riscv32 positive sat shift max")

    // zigdebug2 CPU context fp checks the 29-register threshold before 6.
    let regs30 = [
        0, 1, 2, 3, 4, 5, 60, 7, 8, 9,
        10, 11, 12, 13, 14, 15, 16, 17, 18, 19,
        20, 21, 22, 23, 24, 25, 26, 27, 28, 29,
    ]
    let ctx30 = zigdebug2.cpu_context_make(regs30, 8)
    testing.equal(zigdebug2.cpu_context_get_fp(ctx30), 29, "zigdebug2 fp uses register 29 when long")
    let ctx7 = zigdebug2.cpu_context_make([0, 1, 2, 3, 4, 5, 60], 8)
    testing.equal(zigdebug2.cpu_context_get_fp(ctx7), 60, "zigdebug2 fp uses register 6 for short context")
    let ctx6 = zigdebug2.cpu_context_make([0, 1, 2, 3, 4, 5], 8)
    testing.equal(zigdebug2.cpu_context_get_fp(ctx6), 0, "zigdebug2 fp zero for tiny context")

    // zigdebug2 self unwinder advances frames and preserves fp.
    let mutable unwind = zigdebug2.self_unwinder_compute_rules(
        zigdebug2.self_unwinder_init([10, 20, 30], 7), [1, 2])
    let first = zigdebug2.self_unwinder_next(unwind)
    when first is {
        Option.some(value: frame) => { testing.equal(frame, 10, "self unwinder first frame") }
        Option.none => { testing.fail("self unwinder first frame missing") }
    }
    testing.equal(unwind.frames.length(), 2, "self unwinder advanced frame count")
    testing.equal(unwind.frames[0], 20, "self unwinder next head")
    testing.equal(zigdebug2.self_unwinder_get_fp(unwind), 7, "self unwinder keeps fp")
    let second = zigdebug2.self_unwinder_next(unwind)
    when second is {
        Option.some(value: frame) => { testing.equal(frame, 20, "self unwinder second frame") }
        Option.none => { testing.fail("self unwinder second frame missing") }
    }
    let third = zigdebug2.self_unwinder_next(unwind)
    when third is {
        Option.some(value: frame) => { testing.equal(frame, 30, "self unwinder third frame") }
        Option.none => { testing.fail("self unwinder third frame missing") }
    }
    testing.equal(unwind.frames.length(), 0, "self unwinder empty after drain")
    let drained = zigdebug2.self_unwinder_next(unwind)
    when drained is {
        Option.some(value: _) => { testing.fail("self unwinder drained should be none") }
        Option.none => { }
    }

    // rpprof label decoding enforces digits and bounds for key/value lengths.
    let valid_labels = rpprof.labels_decode("1:1:a1:b")
    testing.equal(valid_labels.labels.length(), 1, "rpprof decode valid count")
    testing.equal(valid_labels.labels[0].key, "a", "rpprof decode valid key")
    testing.equal(valid_labels.labels[0].value, "b", "rpprof decode valid value")
    testing.equal(rpprof.labels_decode("1:+1:a1:b").labels.length(), 0, "rpprof reject non-digit key length")
    testing.equal(rpprof.labels_decode("1:1:a+1:b").labels.length(), 0, "rpprof reject non-digit value length")
    testing.equal(rpprof.labels_decode("1:5:a1:b").labels.length(), 0, "rpprof reject oversized key length")
    testing.equal(rpprof.labels_decode("1:1:a9:b").labels.length(), 0, "rpprof reject oversized value length")
    testing.equal(rpprof.labels_decode("1:999999999999999999999999:a1:b").labels.length(), 0, "rpprof reject overflowing key length")

    // rpc JSON message framing terminates scalar and root-string JSON values.
    testing.equal(rpc.message_end(bytes.from_string("123"), 0), 3, "rpc scalar number at buffer end")
    testing.equal(rpc.message_end(bytes.from_string("123\n456"), 0), 3, "rpc scalar number before whitespace")
    testing.equal(rpc.message_end(bytes.from_string("true"), 0), 4, "rpc scalar true")
    testing.equal(rpc.message_end(bytes.from_string("\"hi\""), 0), 4, "rpc root string")
    testing.equal(rpc.message_end(bytes.from_string("\"a\\\"b\""), 0), 6, "rpc escaped root string")
    testing.equal(rpc.message_end(bytes.from_string("{{\"a\":1}}"), 0), 7, "rpc object framing")
    testing.equal(rpc.message_end(bytes.from_string("  42"), 0), 4, "rpc scalar with leading whitespace")
    testing.equal(rpc.message_end(bytes.from_string("\"unterminated"), 0), -1, "rpc unterminated string")
    testing.equal(rpc.message_end(bytes.from_string("   "), 0), -1, "rpc empty scalar")
    testing.equal(rpc.message_end(bytes.from_string("xx123"), 2), 5, "rpc scalar start offset")

    // smtp reply codes require exactly three ASCII digits.
    when smtp.parse_code("250 OK") is {
        Result.ok(value: code) => { testing.equal(code, 250, "smtp valid code") }
        Result.error(problem: e) => { testing.fail("smtp valid code rejected: " + e.message) }
    }
    when smtp.parse_code("999") is {
        Result.ok(value: code) => { testing.equal(code, 999, "smtp max code") }
        Result.error(problem: e) => { testing.fail("smtp max code rejected: " + e.message) }
    }
    when smtp.parse_code("+50") is {
        Result.ok(value: _) => { testing.fail("smtp accepted signed code") }
        Result.error(problem: _) => { }
    }
    when smtp.parse_code("-50") is {
        Result.ok(value: _) => { testing.fail("smtp accepted negative code") }
        Result.error(problem: _) => { }
    }
    when smtp.parse_code(" 50") is {
        Result.ok(value: _) => { testing.fail("smtp accepted whitespace code") }
        Result.error(problem: _) => { }
    }
    when smtp.parse_code("25x") is {
        Result.ok(value: _) => { testing.fail("smtp accepted non-digit code") }
        Result.error(problem: _) => { }
    }

    // buildinfo replacement state resets on a mod line and consumes pending replace.
    let mod_text = "path\texample.com/app\n" +
        "dep\texample.com/dep\tv1.0.0\th1:dep\n" +
        "mod\texample.com/app\tv2.0.0\th1:app\n" +
        "=>\texample.com/app\tv2.0.1\th1:rep\n"
    when buildinfo.parse_modinfo(mod_text) is {
        Result.ok(value: info) => {
            testing.equal(info.path, "example.com/app", "buildinfo path")
            testing.equal(info.main.version, "v2.0.0", "buildinfo main version")
            testing.equal(info.main.replace_path, "example.com/app", "buildinfo mod replacement targets main")
            testing.equal(info.main.replace_version, "v2.0.1", "buildinfo main replace version")
            testing.equal(info.main.replace_sum, "h1:rep", "buildinfo main replace sum")
            testing.equal(info.deps.length(), 1, "buildinfo dep count")
            testing.equal(info.deps[0].replace_path, "", "buildinfo dep not overwritten by main replacement")
        }
        Result.error(problem: e) => { testing.fail("buildinfo parse_modinfo failed: " + e.message) }
    }
    let mod_only = "mod\texample.com/app\tv1.0.0\th1:app\n" +
        "=>\texample.com/app\tv1.0.1\th1:rep2\n"
    when buildinfo.parse_modinfo(mod_only) is {
        Result.ok(value: info) => {
            testing.equal(info.main.replace_path, "example.com/app", "buildinfo main replacement after mod")
            testing.equal(info.main.replace_version, "v1.0.1", "buildinfo main replace version after mod")
        }
        Result.error(problem: e) => { testing.fail("buildinfo main replacement failed: " + e.message) }
    }
    let dep_replace = "mod\texample.com/app\tv1.0.0\th1:app\n" +
        "dep\texample.com/dep\tv1.2.3\th1:dep\n" +
        "=>\texample.com/other\tv1.2.4\th1:dep2\n"
    when buildinfo.parse_modinfo(dep_replace) is {
        Result.ok(value: info) => {
            testing.equal(info.main.replace_path, "", "buildinfo dep replacement leaves main untouched")
            testing.equal(info.deps.length(), 1, "buildinfo dep replacement count")
            testing.equal(info.deps[0].replace_path, "example.com/other", "buildinfo dep replacement path")
        }
        Result.error(problem: e) => { testing.fail("buildinfo dep replacement failed: " + e.message) }
    }
    print("ext_mop_regression_test ok\n")
}

import gofmtx
import gotmpl
import testing
function main() {
    testing.equal(gofmtx.sprint([gotmpl.string("a"), gotmpl.string("b")]), "ab")
    testing.equal(gofmtx.sprint([gotmpl.int(1), gotmpl.int(2)]), "1 2")
    testing.equal(gofmtx.sprintln([gotmpl.string("x")]), "x\n")
    testing.equal(gofmtx.sprintf("%s=%d", [gotmpl.string("n"), gotmpl.int(42)]), "n=42")
    testing.equal(gofmtx.sprintf("%05d", [gotmpl.int(42)]), "00042")
    testing.equal(gofmtx.sprintf("%4s|", [gotmpl.string("ab")]), "  ab|")
    testing.equal(gofmtx.sprintf("%q", [gotmpl.string("a\"b")]), "\"a\\\"b\"")
    testing.equal(gofmtx.sprintf("%.2f", [gotmpl.float(3.14159)]), "3.14")
    testing.equal(gofmtx.sprintf("%x", [gotmpl.int(255)]), "ff")
    testing.equal(gofmtx.sprintf("%t", [gotmpl.bool(true)]), "true")
    let buf = gotmpl.fields([])
    let mutable dst = new_string_builder()
    testing.equal(gofmtx.fprintf(dst, "%d-%s", [gotmpl.int(1), gotmpl.string("a")]), 3)
    testing.equal(dst.to_string(), "1-a")
    let arr = gofmtx.append([], [gotmpl.string("hi")])
    testing.equal(arr.length(), 2)
    let err = gofmtx.errorf("bad %d", [gotmpl.int(7)])
    testing.equal(err.message, "bad 7")
    let st = GoFmtState(width: 5, has_width: true, precision: 2, has_precision: true, flags: "-", output: "")
    testing.is_true(gofmtx.state_flag(st, 45))
    testing.equal(gofmtx.state_width(st).value, 5)
    testing.equal(gofmtx.state_precision(st).value, 2)
    testing.equal(gofmtx.format_string(st, 115), "%-5.2s")
    let mutable st2 = GoFmtState(width: 1, has_width: true, precision: 0, has_precision: false, flags: "", output: "")
    when gofmtx.state_write(st2, "hi") is {
        Result.ok(value: n) => { testing.equal(n, 2) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    testing.equal(st2.output, "hi")
    let ss = GoFmtScanState(input: "  42 abc", pos: 0, last_pos: 0, width: 0, has_width: false)
    gofmtx.scan_state_skip_space(ss)
    testing.equal(ss.pos, 2)
    let tok = gofmtx.scan_state_token(ss, false, function(code: integer) -> boolean { return gofmtx.token_pred_default(code) })
    testing.equal(tok, "42")
    testing.equal(gofmtx.scan_state_width(ss).value, 2)
    let res = gofmtx.sscan("10 2.5 true", [gotmpl.int(0), gotmpl.float(0.0), gotmpl.bool(false)])
    when res is {
        Result.ok(value: vals) => {
            testing.equal(vals.length(), 3)
            testing.equal(vals[0].number, 10)
            testing.equal(vals[1].real, 2.5)
            testing.is_true(vals[2].flag)
        }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let res2 = gofmtx.sscanf("x=7", "x=%d", [gotmpl.int(0)])
    when res2 is {
        Result.ok(value: vals2) => { testing.equal(vals2[0].number, 7) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    print("gofmtx ok")
}

import fmtx
import testing

function main() {
    let f = fmtx.formatter_new()
    fmtx.write_str(f, "hello")
    fmtx.write_fmt(f, " world")
    testing.equal(fmtx.formatter_contents(f), "hello world")
    let list = fmtx.debuglist_new()
    fmtx.debuglist_entry(list, "1")
    fmtx.debuglist_entry(list, "2")
    testing.equal(fmtx.debuglist_finish(list), "[1, 2]")
    let st = fmtx.debugstruct_new("Point")
    fmtx.debugstruct_field(st, "x", "1")
    fmtx.debugstruct_field(st, "y", "2")
    testing.equal(fmtx.debugstruct_finish(st), "Point {{ x: 1, y: 2 }}")
    let mp = fmtx.debugmap_new()
    fmtx.debugmap_entry(mp, "a", "1")
    testing.equal(fmtx.debugmap_finish(mp), "{{a: 1}}")
    testing.equal(fmtx.binary(5), "101")
    testing.equal(fmtx.lower_hex(255), "ff")
    testing.equal(fmtx.upper_hex(255), "FF")
    let o = fmtx.options_width(fmtx.options_new(), 5)
    testing.equal(fmtx.options_get_width(o), 5)
    testing.equal(fmtx.pad_string("ab", 4, Alignment.right, '0'), "00ab")
    testing.equal(fmtx.pad_string("ab", 5, Alignment.center, '.'), ".ab..")
}

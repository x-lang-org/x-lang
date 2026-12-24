import errors
import goscanner
import testing
function main() {
    let mutable s = goscanner.new("package main\nfunc f(x int) int {{ return x + 1 }}")
    testing.equal(goscanner.scan(s), 78)
    testing.equal(s.literal, "package")
    testing.equal(goscanner.scan(s), 4)
    testing.equal(s.literal, "main")
    testing.equal(goscanner.scan(s), 71)
    testing.equal(s.literal, "func")
    let mutable found_paren = false
    let mutable tokens = 0
    let mutable stop = false
    while not stop {
        let t = goscanner.scan(s)
        tokens += 1
        if t == 49 then { found_paren = true }
        if t == 1 then { stop = true }
    }
    testing.is_true(found_paren)
    testing.equal(goscanner.error_count(s), 0)
    let mutable el = GoScannerErrorList(items: [])
    goscanner.error_list_add(el, GoScanError(pos: 10, msg: "b"))
    goscanner.error_list_add(el, GoScanError(pos: 5, msg: "a"))
    goscanner.error_list_add(el, GoScanError(pos: 6, msg: "a"))
    testing.equal(goscanner.error_list_len(el), 3)
    goscanner.error_list_sort(el)
    testing.equal(el.items[0].pos, 5)
    goscanner.error_list_remove_multiples(el)
    testing.equal(goscanner.error_list_len(el), 2)
    testing.equal(goscanner.error_string(el.items[0]), "scanner: a")
    goscanner.error_list_reset(el)
    testing.equal(goscanner.error_list_len(el), 0)
    let s2 = goscanner.scanner_init("x", false)
    testing.equal(goscanner.scanner_end(s2), 0)
    print("goscanner ok")
}

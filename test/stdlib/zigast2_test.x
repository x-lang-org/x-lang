import testing
import zigast2

function main() {
    let c = zigast2.ast_arrayinit("const a = [_]i32")
    testing.equal(c.tag, "l_bracket")
    testing.equal(zigast2.first_token("const x = 1;"), 0)
    testing.is_true(zigast2.last_token("const x = 1;") > 0)
    let sp = zigast2.tokens_to_span(1, 5)
    testing.equal(sp.end, 5)
    let decls = zigast2.root_decls("const x = 1;\nfn f() void")
    testing.is_true(decls.length() >= 1)
    print("zigast2 ok")
}

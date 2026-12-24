import testing
import zigast

function main() {
    let toks = zigast.tokenize("const x = 42; // hi\nfn add(a: i32) i32 " + ob() + " return a + 1; " + cb())
    testing.is_true(toks.length() > 10)
    testing.equal(toks[0].tag, "keyword_const")
    testing.equal(toks[1].tag, "identifier")
    testing.equal(zigast.token_slice("const x = 1", toks[1]), "x")
    testing.is_true(zigast.balanced("fn f() void " + ob() + " return; " + cb()))
    testing.is_false(zigast.balanced("fn f( " + ob() + " " + cb()))
    testing.equal(zigast.token_at("  @import", 0).tag, "builtin")
    let loc = zigast.source_location("a\nbc", 3)
    testing.equal(loc.line, 2)
    testing.equal(loc.column, 2)
    testing.is_true(zigast.match_literal("  +", "+"))
    testing.is_true(zigast.match_literal_word("pub fn", "pub"))
    testing.is_false(zigast.match_literal_word("public", "pub"))
    print("zigast ok")
}

function ob() -> string {
    let mutable b = new_string_builder()
    b.append_char(123 as character)
    return b.to_string()
}
function cb() -> string {
    let mutable b = new_string_builder()
    b.append_char(125 as character)
    return b.to_string()
}

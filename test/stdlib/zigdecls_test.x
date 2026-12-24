import testing
import zigasttypes
import zigast
import zigmiscdecl

function main() {
    let tree = ZigAst(source: "x", tokens: [], balanced: true)
    testing.equal(tree.source, "x")
    let full = ZigAstFull(source: "x")
    testing.equal(full.source, "x")
    let err = ZigMiscDecl_Server_Message(value: "ok", code: 0)
    testing.equal(err.code, 0)
    let tag = zigasttypes_zig_ast_mode_probe()
    testing.is_true(tag)
    print("zigdecls ok")
}

function zigasttypes_zig_ast_mode_probe() -> boolean {
    let m = ZigAstMode.zig
    when m is {
        ZigAstMode.zig => { return true }
        ZigAstMode.zon => { return false }
    }
}

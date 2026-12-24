import goast
import gotoken
import goprinter
import strings
import testing
function main() {
    let pkg_ident = GoIdent(NamePos: 0, Name: "demo", Obj: Option.none)
    let main_ident = GoIdent(NamePos: 10, Name: "main", Obj: Option.none)
    let params = GoFieldList(Opening: 0, List: [], Closing: 0)
    let ft = GoFuncType(Func: 0, TypeParams: Option.none, Params: params, Results: Option.none)
    let ret = GoReturnStmt(Return: 0, Results: [])
    let blk = GoBlockStmt(Lbrace: 0, List: [GoAstNode.node_returnStmt(value: ret)], Rbrace: 0)
    let fd = GoFuncDecl(Doc: Option.none, Recv: Option.none, Name: main_ident, Type: ft, Body: Option.some(value: blk))
    let file = GoAstFile(Doc: Option.none, Package: 0, Name: pkg_ident, Decls: [GoAstNode.node_funcDecl(value: fd)], FileStart: 0, FileEnd: 0, Scope: Option.none, Imports: [], Unresolved: [], Comments: [], GoVersion: "")
    let text = goprinter.print(GoAstNode.node_file(value: file))
    testing.is_true(text.length() > 0)
    testing.is_true(strings.starts_with(text, "package demo\n"))
    testing.is_true(strings.contains(text, "func main()"))
    testing.is_true(strings.contains(text, "return"))
    let cfg = GoPrinterConfig(mode: goprinter.USESPACES, tabwidth: 4, indent: 0)
    let text2 = goprinter.fprint(cfg, GoAstNode.node_file(value: file))
    testing.is_true(strings.contains(text2, "    return"))
    let cn = GoCommentedNode(comments: [], node: GoAstNode.node_ident(value: main_ident))
    when cn.node is {
        GoAstNode.node_ident(value: id) => { testing.equal(id.Name, "main") }
        _ => { testing.is_true(false) }
    }
    print("goprinter ok")
}

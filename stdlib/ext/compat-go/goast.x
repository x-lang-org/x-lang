// X standard library: Go abstract syntax tree model (module goast)
//
// Implements the public data model of Go's go/ast package: every AST node
// as an X record wrapped in the GoAstNode choice, with Pos/End position
// rules, Walk/Inspect/Preorder traversal, scopes/objects/packages, comment
// handling, directive parsing and declaration filtering helpers.

module goast

import errors
import gotoken
import strings
import unicode

alias GoNode = GoAstNode
alias GoExpr = GoAstNode
alias GoStmt = GoAstNode
alias GoDecl = GoAstNode
alias GoSpec = GoAstNode

constant GOAST_BAD = 0
constant GOAST_PKG = 1
constant GOAST_CON = 2
constant GOAST_TYP = 3
constant GOAST_VAR = 4
constant GOAST_FUN = 5
constant GOAST_LBL = 6
constant GOAST_SEND = 1
constant GOAST_RECV = 2
constant GOAST_FILTER_FUNC_DUPLICATES = 1
constant GOAST_FILTER_UNASSOCIATED_COMMENTS = 2
constant GOAST_FILTER_IMPORT_DUPLICATES = 4

record GoObject {
    Kind: integer,
    Name: string,
    Decl: Option<GoAstNode>,
    Data: Option<GoAstNode>,
    Type: Option<GoAstNode>,
}

record GoScope {
    Outer: Option<GoScope>,
    Objects: [GoObject],
}

record GoPackage {
    Name: string,
    Scope: GoScope,
    Imports: [GoAstNode],
    Files: [GoAstNode],
}

record GoDirective {
    Slash: integer,
    Tool: string,
    Name: string,
    Args: string,
    ArgsPos: integer,
}

record GoDirectiveArg {
    Pos: integer,
    Arg: string,
}

record GoComment {
    Slash: integer,
    Text: string,
}

record GoCommentGroup {
    List: [GoComment],
}

record GoField {
    Doc: Option<GoCommentGroup>,
    Names: [GoIdent],
    Type: Option<GoAstNode>,
    Tag: Option<GoBasicLit>,
    Comment: Option<GoCommentGroup>,
}

record GoFieldList {
    Opening: integer,
    List: [GoField],
    Closing: integer,
}

record GoAstFile {
    Doc: Option<GoCommentGroup>,
    Package: integer,
    Name: GoIdent,
    Decls: [GoAstNode],
    FileStart: integer,
    FileEnd: integer,
    Scope: Option<GoScope>,
    Imports: [GoAstNode],
    Unresolved: [GoIdent],
    Comments: [GoCommentGroup],
    GoVersion: string,
}

record GoCommentMap {
    Entries: [[integer]],
    Comments: [GoCommentGroup],
}

record GoBadExpr {
    From: integer,
    To: integer,
}

record GoIdent {
    NamePos: integer,
    Name: string,
    Obj: Option<GoObject>,
    function Pos(self) -> integer { return self.NamePos }
    function End(self) -> integer { return self.NamePos + self.Name.length() }
    function String(self) -> string { return self.Name }
    function IsExported(self) -> boolean {
        if self.Name.length() == 0 then { return false }
        return unicode.is_upper(self.Name[0])
    }
}

record GoEllipsis {
    Ellipsis: integer,
    Elt: Option<GoAstNode>,
}

record GoBasicLit {
    ValuePos: integer,
    Kind: integer,
    Value: string,
    ValueEnd: integer,
}

record GoFuncLit {
    Type: GoFuncType,
    Body: GoBlockStmt,
}

record GoCompositeLit {
    Type: Option<GoAstNode>,
    Lbrace: integer,
    Elts: [GoAstNode],
    Rbrace: integer,
    Incomplete: boolean,
}

record GoParenExpr {
    Lparen: integer,
    X: GoAstNode,
    Rparen: integer,
}

record GoSelectorExpr {
    X: GoAstNode,
    Sel: GoIdent,
}

record GoIndexExpr {
    X: GoAstNode,
    Lbrack: integer,
    Index: GoAstNode,
    Rbrack: integer,
}

record GoIndexListExpr {
    X: GoAstNode,
    Lbrack: integer,
    Indices: [GoAstNode],
    Rbrack: integer,
}

record GoSliceExpr {
    X: GoAstNode,
    Lbrack: integer,
    Low: Option<GoAstNode>,
    High: Option<GoAstNode>,
    Max: Option<GoAstNode>,
    Slice3: boolean,
    Rbrack: integer,
}

record GoTypeAssertExpr {
    X: GoAstNode,
    Lparen: integer,
    Type: Option<GoAstNode>,
    Rparen: integer,
}

record GoCallExpr {
    Fun: GoAstNode,
    Lparen: integer,
    Args: [GoAstNode],
    Ellipsis: integer,
    Rparen: integer,
}

record GoStarExpr {
    Star: integer,
    X: GoAstNode,
}

record GoUnaryExpr {
    OpPos: integer,
    Op: integer,
    X: GoAstNode,
}

record GoBinaryExpr {
    X: GoAstNode,
    OpPos: integer,
    Op: integer,
    Y: GoAstNode,
}

record GoKeyValueExpr {
    Key: GoAstNode,
    Colon: integer,
    Value: GoAstNode,
}

record GoArrayType {
    Lbrack: integer,
    Len: Option<GoAstNode>,
    Elt: GoAstNode,
}

record GoStructType {
    Struct: integer,
    Fields: GoFieldList,
    Incomplete: boolean,
}

record GoFuncType {
    Func: integer,
    TypeParams: Option<GoFieldList>,
    Params: GoFieldList,
    Results: Option<GoFieldList>,
}

record GoInterfaceType {
    Interface: integer,
    Methods: GoFieldList,
    Incomplete: boolean,
}

record GoMapType {
    Map: integer,
    Key: GoAstNode,
    Value: GoAstNode,
}

record GoChanType {
    Begin: integer,
    Arrow: integer,
    Dir: integer,
    Value: GoAstNode,
}

record GoBadStmt {
    From: integer,
    To: integer,
}

record GoDeclStmt {
    Decl: GoAstNode,
}

record GoEmptyStmt {
    Semicolon: integer,
    Implicit: boolean,
}

record GoLabeledStmt {
    Label: GoIdent,
    Colon: integer,
    Stmt: GoAstNode,
}

record GoExprStmt {
    X: GoAstNode,
}

record GoSendStmt {
    Chan: GoAstNode,
    Arrow: integer,
    Value: GoAstNode,
}

record GoIncDecStmt {
    X: GoAstNode,
    TokPos: integer,
    Tok: integer,
}

record GoAssignStmt {
    Lhs: [GoAstNode],
    TokPos: integer,
    Tok: integer,
    Rhs: [GoAstNode],
}

record GoGoStmt {
    Go: integer,
    Call: GoAstNode,
}

record GoDeferStmt {
    Defer: integer,
    Call: GoAstNode,
}

record GoReturnStmt {
    Return: integer,
    Results: [GoAstNode],
}

record GoBranchStmt {
    TokPos: integer,
    Tok: integer,
    Label: Option<GoIdent>,
}

record GoBlockStmt {
    Lbrace: integer,
    List: [GoAstNode],
    Rbrace: integer,
}

record GoIfStmt {
    If: integer,
    Init: Option<GoAstNode>,
    Cond: GoAstNode,
    Body: GoBlockStmt,
    Else: Option<GoAstNode>,
}

record GoCaseClause {
    Case: integer,
    List: [GoAstNode],
    Colon: integer,
    Body: [GoAstNode],
}

record GoSwitchStmt {
    Switch: integer,
    Init: Option<GoAstNode>,
    Tag: Option<GoAstNode>,
    Body: GoBlockStmt,
}

record GoTypeSwitchStmt {
    Switch: integer,
    Init: Option<GoAstNode>,
    Assign: GoAstNode,
    Body: GoBlockStmt,
}

record GoCommClause {
    Case: integer,
    Comm: Option<GoAstNode>,
    Colon: integer,
    Body: [GoAstNode],
}

record GoSelectStmt {
    Select: integer,
    Body: GoBlockStmt,
}

record GoForStmt {
    For: integer,
    Init: Option<GoAstNode>,
    Cond: Option<GoAstNode>,
    Post: Option<GoAstNode>,
    Body: GoBlockStmt,
}

record GoRangeStmt {
    For: integer,
    Key: Option<GoAstNode>,
    Value: Option<GoAstNode>,
    TokPos: integer,
    Tok: integer,
    Range: integer,
    X: GoAstNode,
    Body: GoBlockStmt,
}

record GoBadDecl {
    From: integer,
    To: integer,
}

record GoGenDecl {
    Doc: Option<GoCommentGroup>,
    TokPos: integer,
    Tok: integer,
    Lparen: integer,
    Specs: [GoAstNode],
    Rparen: integer,
}

record GoFuncDecl {
    Doc: Option<GoCommentGroup>,
    Recv: Option<GoFieldList>,
    Name: GoIdent,
    Type: GoFuncType,
    Body: Option<GoBlockStmt>,
}

record GoImportSpec {
    Doc: Option<GoCommentGroup>,
    Name: Option<GoIdent>,
    Path: GoBasicLit,
    Comment: Option<GoCommentGroup>,
    EndPos: integer,
}

record GoValueSpec {
    Doc: Option<GoCommentGroup>,
    Names: [GoIdent],
    Type: Option<GoAstNode>,
    Values: [GoAstNode],
    Comment: Option<GoCommentGroup>,
}

record GoTypeSpec {
    Doc: Option<GoCommentGroup>,
    Name: GoIdent,
    TypeParams: Option<GoFieldList>,
    Assign: integer,
    Type: GoAstNode,
    Comment: Option<GoCommentGroup>,
}

choice GoAstNode {
    node_badExpr(value: GoBadExpr),
    node_ident(value: GoIdent),
    node_ellipsis(value: GoEllipsis),
    node_basicLit(value: GoBasicLit),
    node_funcLit(value: GoFuncLit),
    node_compositeLit(value: GoCompositeLit),
    node_parenExpr(value: GoParenExpr),
    node_selectorExpr(value: GoSelectorExpr),
    node_indexExpr(value: GoIndexExpr),
    node_indexListExpr(value: GoIndexListExpr),
    node_sliceExpr(value: GoSliceExpr),
    node_typeAssertExpr(value: GoTypeAssertExpr),
    node_callExpr(value: GoCallExpr),
    node_starExpr(value: GoStarExpr),
    node_unaryExpr(value: GoUnaryExpr),
    node_binaryExpr(value: GoBinaryExpr),
    node_keyValueExpr(value: GoKeyValueExpr),
    node_arrayType(value: GoArrayType),
    node_structType(value: GoStructType),
    node_funcType(value: GoFuncType),
    node_interfaceType(value: GoInterfaceType),
    node_mapType(value: GoMapType),
    node_chanType(value: GoChanType),
    node_badStmt(value: GoBadStmt),
    node_declStmt(value: GoDeclStmt),
    node_emptyStmt(value: GoEmptyStmt),
    node_labeledStmt(value: GoLabeledStmt),
    node_exprStmt(value: GoExprStmt),
    node_sendStmt(value: GoSendStmt),
    node_incDecStmt(value: GoIncDecStmt),
    node_assignStmt(value: GoAssignStmt),
    node_goStmt(value: GoGoStmt),
    node_deferStmt(value: GoDeferStmt),
    node_returnStmt(value: GoReturnStmt),
    node_branchStmt(value: GoBranchStmt),
    node_blockStmt(value: GoBlockStmt),
    node_ifStmt(value: GoIfStmt),
    node_caseClause(value: GoCaseClause),
    node_switchStmt(value: GoSwitchStmt),
    node_typeSwitchStmt(value: GoTypeSwitchStmt),
    node_commClause(value: GoCommClause),
    node_selectStmt(value: GoSelectStmt),
    node_forStmt(value: GoForStmt),
    node_rangeStmt(value: GoRangeStmt),
    node_badDecl(value: GoBadDecl),
    node_genDecl(value: GoGenDecl),
    node_funcDecl(value: GoFuncDecl),
    node_importSpec(value: GoImportSpec),
    node_valueSpec(value: GoValueSpec),
    node_typeSpec(value: GoTypeSpec),
    node_file(value: GoAstFile),
}


function goast_some_node(value: GoAstNode) -> Option<GoAstNode> {
    return Option.some(value: value)
}

function goast_option_node_pos(opt: Option<GoAstNode>) -> integer {
    when opt is {
        Option.some(value: n) => { return goast_pos(n) }
        Option.none => { return 0 }
    }
}

function goast_option_node_end(opt: Option<GoAstNode>) -> integer {
    when opt is {
        Option.some(value: n) => { return goast_end(n) }
        Option.none => { return 0 }
    }
}

function goast_option_fieldlist_pos(opt: Option<GoFieldList>) -> integer {
    when opt is {
        Option.some(value: fl) => { return goast_fieldlist_pos(fl) }
        Option.none => { return 0 }
    }
}

function goast_option_fieldlist_end(opt: Option<GoFieldList>) -> integer {
    when opt is {
        Option.some(value: fl) => { return goast_fieldlist_end(fl) }
        Option.none => { return 0 }
    }
}

function goast_fieldlist_pos(fl: GoFieldList) -> integer {
    if fl.Opening != 0 then { return fl.Opening }
    if fl.List.length() > 0 then { return goast_field_pos(fl.List[0]) }
    return 0
}

function goast_fieldlist_end(fl: GoFieldList) -> integer {
    if fl.Closing != 0 then { return fl.Closing + 1 }
    if fl.List.length() > 0 then { return goast_field_end(fl.List[fl.List.length() - 1]) }
    return 0
}

function goast_field_pos(f: GoField) -> integer {
    if f.Names.length() > 0 then { return f.Names[0].NamePos }
    return goast_option_node_pos(f.Type)
}

function goast_field_end(f: GoField) -> integer {
    when f.Tag is {
        Option.some(value: tag) => { return goast_basiclit_end(tag) }
        Option.none => { return goast_option_node_end(f.Type) }
    }
}

function goast_fieldlist_num_fields(fl: GoFieldList) -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < fl.List.length() {
        let n = fl.List[i].Names.length()
        if n == 0 then {
            count += 1
        } else {
            count += n
        }
        i += 1
    }
    return count
}

function goast_basiclit_end(b: GoBasicLit) -> integer {
    if b.ValueEnd != 0 then { return b.ValueEnd }
    return b.ValuePos + b.Value.length()
}

function goast_comment_end(c: GoComment) -> integer {
    return c.Slash + c.Text.length()
}

function goast_commentgroup_pos(g: GoCommentGroup) -> integer {
    if g.List.length() == 0 then { return 0 }
    return g.List[0].Slash
}

function goast_commentgroup_end(g: GoCommentGroup) -> integer {
    if g.List.length() == 0 then { return 0 }
    return goast_comment_end(g.List[g.List.length() - 1])
}


function goast_pos(n: GoAstNode) -> integer {
    when n is {
        GoAstNode.node_badExpr(value: v) => { return v.From }
        GoAstNode.node_ident(value: v) => { return goast_ident_pos(v) }
        GoAstNode.node_ellipsis(value: v) => { return v.Ellipsis }
        GoAstNode.node_basicLit(value: v) => { return v.ValuePos }
        GoAstNode.node_funcLit(value: v) => { return goast_functype_pos(v.Type) }
        GoAstNode.node_compositeLit(value: v) => { return goast_compositelit_pos(v) }
        GoAstNode.node_parenExpr(value: v) => { return v.Lparen }
        GoAstNode.node_selectorExpr(value: v) => { return goast_pos(v.X) }
        GoAstNode.node_indexExpr(value: v) => { return goast_pos(v.X) }
        GoAstNode.node_indexListExpr(value: v) => { return goast_pos(v.X) }
        GoAstNode.node_sliceExpr(value: v) => { return goast_pos(v.X) }
        GoAstNode.node_typeAssertExpr(value: v) => { return goast_pos(v.X) }
        GoAstNode.node_callExpr(value: v) => { return goast_pos(v.Fun) }
        GoAstNode.node_starExpr(value: v) => { return v.Star }
        GoAstNode.node_unaryExpr(value: v) => { return v.OpPos }
        GoAstNode.node_binaryExpr(value: v) => { return goast_pos(v.X) }
        GoAstNode.node_keyValueExpr(value: v) => { return goast_pos(v.Key) }
        GoAstNode.node_arrayType(value: v) => { return v.Lbrack }
        GoAstNode.node_structType(value: v) => { return v.Struct }
        GoAstNode.node_funcType(value: v) => { return goast_functype_pos(v) }
        GoAstNode.node_interfaceType(value: v) => { return v.Interface }
        GoAstNode.node_mapType(value: v) => { return v.Map }
        GoAstNode.node_chanType(value: v) => { return v.Begin }
        GoAstNode.node_badStmt(value: v) => { return v.From }
        GoAstNode.node_declStmt(value: v) => { return goast_pos(v.Decl) }
        GoAstNode.node_emptyStmt(value: v) => { return v.Semicolon }
        GoAstNode.node_labeledStmt(value: v) => { return v.Label.NamePos }
        GoAstNode.node_exprStmt(value: v) => { return goast_pos(v.X) }
        GoAstNode.node_sendStmt(value: v) => { return goast_pos(v.Chan) }
        GoAstNode.node_incDecStmt(value: v) => { return goast_pos(v.X) }
        GoAstNode.node_assignStmt(value: v) => { return goast_assignstmt_pos(v) }
        GoAstNode.node_goStmt(value: v) => { return v.Go }
        GoAstNode.node_deferStmt(value: v) => { return v.Defer }
        GoAstNode.node_returnStmt(value: v) => { return v.Return }
        GoAstNode.node_branchStmt(value: v) => { return v.TokPos }
        GoAstNode.node_blockStmt(value: v) => { return v.Lbrace }
        GoAstNode.node_ifStmt(value: v) => { return v.If }
        GoAstNode.node_caseClause(value: v) => { return v.Case }
        GoAstNode.node_switchStmt(value: v) => { return v.Switch }
        GoAstNode.node_typeSwitchStmt(value: v) => { return v.Switch }
        GoAstNode.node_commClause(value: v) => { return v.Case }
        GoAstNode.node_selectStmt(value: v) => { return v.Select }
        GoAstNode.node_forStmt(value: v) => { return v.For }
        GoAstNode.node_rangeStmt(value: v) => { return v.For }
        GoAstNode.node_badDecl(value: v) => { return v.From }
        GoAstNode.node_genDecl(value: v) => { return v.TokPos }
        GoAstNode.node_funcDecl(value: v) => { return v.Name.NamePos }
        GoAstNode.node_importSpec(value: v) => { return goast_importspec_pos(v) }
        GoAstNode.node_valueSpec(value: v) => { return goast_valuespec_pos(v) }
        GoAstNode.node_typeSpec(value: v) => { return v.Name.NamePos }
        GoAstNode.node_file(value: v) => { return v.Package }
    }
}

function goast_end(n: GoAstNode) -> integer {
    when n is {
        GoAstNode.node_badExpr(value: v) => { return v.To }
        GoAstNode.node_ident(value: v) => { return v.NamePos + v.Name.length() }
        GoAstNode.node_ellipsis(value: v) => { return goast_ellipsis_end(v) }
        GoAstNode.node_basicLit(value: v) => { return goast_basiclit_end(v) }
        GoAstNode.node_funcLit(value: v) => { return goast_block_end(v.Body) }
        GoAstNode.node_compositeLit(value: v) => { return v.Rbrace + 1 }
        GoAstNode.node_parenExpr(value: v) => { return v.Rparen + 1 }
        GoAstNode.node_selectorExpr(value: v) => { return v.Sel.NamePos + v.Sel.Name.length() }
        GoAstNode.node_indexExpr(value: v) => { return v.Rbrack + 1 }
        GoAstNode.node_indexListExpr(value: v) => { return v.Rbrack + 1 }
        GoAstNode.node_sliceExpr(value: v) => { return v.Rbrack + 1 }
        GoAstNode.node_typeAssertExpr(value: v) => { return v.Rparen + 1 }
        GoAstNode.node_callExpr(value: v) => { return v.Rparen + 1 }
        GoAstNode.node_starExpr(value: v) => { return goast_end(v.X) }
        GoAstNode.node_unaryExpr(value: v) => { return goast_end(v.X) }
        GoAstNode.node_binaryExpr(value: v) => { return goast_end(v.Y) }
        GoAstNode.node_keyValueExpr(value: v) => { return goast_end(v.Value) }
        GoAstNode.node_arrayType(value: v) => { return goast_end(v.Elt) }
        GoAstNode.node_structType(value: v) => { return goast_fieldlist_end(v.Fields) }
        GoAstNode.node_funcType(value: v) => { return goast_functype_end(v) }
        GoAstNode.node_interfaceType(value: v) => { return goast_fieldlist_end(v.Methods) }
        GoAstNode.node_mapType(value: v) => { return goast_end(v.Value) }
        GoAstNode.node_chanType(value: v) => { return goast_end(v.Value) }
        GoAstNode.node_badStmt(value: v) => { return v.To }
        GoAstNode.node_declStmt(value: v) => { return goast_end(v.Decl) }
        GoAstNode.node_emptyStmt(value: v) => { return goast_emptystmt_end(v) }
        GoAstNode.node_labeledStmt(value: v) => { return goast_end(v.Stmt) }
        GoAstNode.node_exprStmt(value: v) => { return goast_end(v.X) }
        GoAstNode.node_sendStmt(value: v) => { return goast_end(v.Value) }
        GoAstNode.node_incDecStmt(value: v) => { return v.TokPos + 2 }
        GoAstNode.node_assignStmt(value: v) => { return goast_assignstmt_end(v) }
        GoAstNode.node_goStmt(value: v) => { return goast_end(v.Call) }
        GoAstNode.node_deferStmt(value: v) => { return goast_end(v.Call) }
        GoAstNode.node_returnStmt(value: v) => { return goast_returnstmt_end(v) }
        GoAstNode.node_branchStmt(value: v) => { return goast_branchstmt_end(v) }
        GoAstNode.node_blockStmt(value: v) => { return goast_block_end(v) }
        GoAstNode.node_ifStmt(value: v) => { return goast_ifstmt_end(v) }
        GoAstNode.node_caseClause(value: v) => { return goast_caseclause_end(v) }
        GoAstNode.node_switchStmt(value: v) => { return goast_block_end(v.Body) }
        GoAstNode.node_typeSwitchStmt(value: v) => { return goast_block_end(v.Body) }
        GoAstNode.node_commClause(value: v) => { return goast_commclause_end(v) }
        GoAstNode.node_selectStmt(value: v) => { return goast_block_end(v.Body) }
        GoAstNode.node_forStmt(value: v) => { return goast_block_end(v.Body) }
        GoAstNode.node_rangeStmt(value: v) => { return goast_block_end(v.Body) }
        GoAstNode.node_badDecl(value: v) => { return v.To }
        GoAstNode.node_genDecl(value: v) => { return goast_gendecl_end(v) }
        GoAstNode.node_funcDecl(value: v) => { return goast_funcdecl_end(v) }
        GoAstNode.node_importSpec(value: v) => { return v.EndPos + 1 }
        GoAstNode.node_valueSpec(value: v) => { return goast_valuespec_end(v) }
        GoAstNode.node_typeSpec(value: v) => { return goast_typespec_end(v) }
        GoAstNode.node_file(value: v) => { return v.FileEnd }
    }
}

function goast_block_end(b: GoBlockStmt) -> integer {
    if b.Rbrace != 0 then { return b.Rbrace + 1 }
    if b.List.length() > 0 then { return goast_end(b.List[b.List.length() - 1]) }
    return b.Lbrace
}

function goast_ident_pos(id: GoIdent) -> integer {
    return id.NamePos
}

function goast_basiclit_pos(b: GoBasicLit) -> integer {
    return b.ValuePos
}

function goast_functype_pos(ft: GoFuncType) -> integer {
    if ft.Func != 0 then { return ft.Func }
    when ft.Params is {
        Option.some(value: p) => { return goast_fieldlist_pos(p) }
        Option.none => { return 0 }
    }
}

function goast_functype_end(ft: GoFuncType) -> integer {
    when ft.Results is {
        Option.some(value: r) => { return goast_fieldlist_end(r) }
        Option.none => { }
    }
    return goast_fieldlist_end(ft.Params)
}

function goast_node_from_ident(id: GoIdent) -> GoAstNode {
    return GoAstNode.node_ident(value: id)
}


function goast_compositelit_pos(v: GoCompositeLit) -> integer {
    when v.Type is {
        Option.some(value: t) => { return goast_pos(t) }
        Option.none => { return v.Lbrace }
    }
}

function goast_funcdecl_end(v: GoFuncDecl) -> integer {
    when v.Body is {
        Option.some(value: b) => { return goast_block_end(b) }
        Option.none => { }
    }
    return goast_functype_end(v.Type)
}

function goast_ifstmt_end(v: GoIfStmt) -> integer {
    when v.Else is {
        Option.some(value: e) => { return goast_end(e) }
        Option.none => { }
    }
    return goast_block_end(v.Body)
}

function goast_importspec_pos(v: GoImportSpec) -> integer {
    when v.Doc is {
        Option.some(value: d) => { return goast_commentgroup_pos(d) }
        Option.none => { }
    }
    when v.Name is {
        Option.some(value: id) => { return id.NamePos }
        Option.none => { return goast_basiclit_pos(v.Path) }
    }
}

function goast_valuespec_pos(v: GoValueSpec) -> integer {
    when v.Doc is {
        Option.some(value: d) => { return goast_commentgroup_pos(d) }
        Option.none => { }
    }
    if v.Names.length() > 0 then { return v.Names[0].NamePos }
    return goast_option_node_pos(v.Type)
}

function goast_valuespec_end(v: GoValueSpec) -> integer {
    when v.Comment is {
        Option.some(value: c) => { return goast_commentgroup_end(c) }
        Option.none => { }
    }
    if v.Values.length() > 0 then { return goast_end(v.Values[v.Values.length() - 1]) }
    return goast_option_node_end(v.Type)
}

function goast_typespec_end(v: GoTypeSpec) -> integer {
    when v.Comment is {
        Option.some(value: c) => { return goast_commentgroup_end(c) }
        Option.none => { }
    }
    return goast_end(v.Type)
}

function goast_branchstmt_end(v: GoBranchStmt) -> integer {
    when v.Label is {
        Option.some(value: l) => { return l.NamePos + l.Name.length() }
        Option.none => { }
    }
    return v.TokPos + gotoken.token_string(v.Tok).length()
}

function goast_ellipsis_end(v: GoEllipsis) -> integer {
    when v.Elt is {
        Option.some(value: e) => { return goast_end(e) }
        Option.none => { }
    }
    return v.Ellipsis + 3
}

function goast_assignstmt_pos(v: GoAssignStmt) -> integer {
    if v.Lhs.length() == 0 then { return 0 }
    return goast_pos(v.Lhs[0])
}

function goast_emptystmt_end(v: GoEmptyStmt) -> integer {
    if v.Implicit then { return v.Semicolon }
    return v.Semicolon + 1
}

function goast_assignstmt_end(v: GoAssignStmt) -> integer {
    if v.Rhs.length() == 0 then { return v.TokPos }
    return goast_end(v.Rhs[v.Rhs.length() - 1])
}

function goast_returnstmt_end(v: GoReturnStmt) -> integer {
    if v.Results.length() == 0 then { return v.Return + 6 }
    return goast_end(v.Results[v.Results.length() - 1])
}

function goast_caseclause_end(v: GoCaseClause) -> integer {
    if v.Body.length() == 0 then { return v.Colon + 1 }
    return goast_end(v.Body[v.Body.length() - 1])
}

function goast_commclause_end(v: GoCommClause) -> integer {
    if v.Body.length() == 0 then { return v.Colon + 1 }
    return goast_end(v.Body[v.Body.length() - 1])
}

function goast_gendecl_end(v: GoGenDecl) -> integer {
    if v.Rparen != 0 then { return v.Rparen + 1 }
    if v.Specs.length() > 0 then { return goast_end(v.Specs[v.Specs.length() - 1]) }
    return v.TokPos + gotoken.token_string(v.Tok).length()
}

// --- package-level helpers ---

function goast_is_exported(name: string) -> boolean {
    if name.length() == 0 then { return false }
    return unicode.is_upper(name[0])
}

function goast_new_ident(name: string) -> GoIdent {
    return GoIdent(NamePos: 0, Name: name, Obj: Option.none)
}

function goast_new_obj(kind: integer, name: string) -> GoObject {
    return GoObject(Kind: kind, Name: name, Decl: Option.none, Data: Option.none, Type: Option.none)
}

function goast_new_scope(outer: Option<GoScope>) -> GoScope {
    return GoScope(Outer: outer, Objects: [])
}

function goast_new_package(fset: GoAstFileSetBox, files: [GoAstFile], importer: integer, universe: Option<GoScope>) -> GoPackage {
    let mutable pkg = GoPackage(Name: "", Scope: GoScope(Outer: universe, Objects: []), Imports: [], Files: [])
    let mutable i = 0
    while i < files.length() {
        let f = files[i]
        if pkg.Name.length() == 0 then {
            pkg.Name = f.Name.Name
        }
        pkg.Files.push(GoAstNode.node_file(value: f))
        i += 1
    }
    return pkg
}

record GoAstFileSetBox {
    base: integer,
}

function goast_unparen(e: GoAstNode) -> GoAstNode {
    let mutable current = e
    let mutable looping = true
    while looping {
        when current is {
            GoAstNode.node_parenExpr(value: p) => { current = p.X }
            _ => { looping = false }
        }
    }
    return current
}

function goast_scope_insert(mutable scope: GoScope, obj: GoObject) -> Option<GoObject> {
    let mutable i = 0
    while i < scope.Objects.length() {
        if scope.Objects[i].Name == obj.Name then {
            return Option.some(value: scope.Objects[i])
        }
        i += 1
    }
    scope.Objects.push(obj)
    return Option.none
}

function goast_scope_lookup(scope: GoScope, name: string) -> Option<GoObject> {
    let mutable i = 0
    while i < scope.Objects.length() {
        if scope.Objects[i].Name == name then {
            return Option.some(value: scope.Objects[i])
        }
        i += 1
    }
    return Option.none
}

function goast_scope_string(scope: GoScope) -> string {
    let mutable out = "scope {{"
    let mutable i = 0
    while i < scope.Objects.length() {
        out = out + "\t" + goast_obj_kind_string(scope.Objects[i].Kind) + " " + scope.Objects[i].Name + "\n"
        i += 1
    }
    out = out + "}}"
    return out
}

function goast_obj_kind_string(kind: integer) -> string {
    if kind == GOAST_BAD then { return "bad" }
    if kind == GOAST_PKG then { return "package" }
    if kind == GOAST_CON then { return "const" }
    if kind == GOAST_TYP then { return "type" }
    if kind == GOAST_VAR then { return "var" }
    if kind == GOAST_FUN then { return "func" }
    if kind == GOAST_LBL then { return "label" }
    return "bad"
}

function goast_comment_text(g: GoCommentGroup) -> string {
    let mutable out = ""
    let mutable i = 0
    while i < g.List.length() {
        let mutable text = g.List[i].Text
        if text.length() >= 2 and text[0] == '/' and text[1] == '/' then {
            text = text[from 2 until text.length()]
            if text.length() > 0 and text[0] == ' ' then { text = text[from 1 until text.length()] }
        } else if text.length() >= 4 and text[0] == '/' and text[1] == '*' then {
            text = text[from 2 until text.length() - 2]
        }
        out = out + text + "\n"
        i += 1
    }
    return out
}

// --- Walk / Inspect / Preorder ---

function goast_walk(v: function(GoAstNode) -> Option<GoAstNode>, n: GoAstNode) {
    let mutable next = v(n)
    when next is {
        Option.none => { return }
        Option.some(value: updated) => { next = Option.some(value: updated) }
    }
    let current = next_value(next)
    let children = goast_children(current)
    let mutable i = 0
    while i < children.length() {
        let child_result = v(children[i])
        when child_result is {
            Option.some(value: replacement) => { goast_walk(v, replacement) }
            Option.none => { }
        }
        i += 1
    }
}

function next_value(opt: Option<GoAstNode>) -> GoAstNode {
    when opt is {
        Option.some(value: x) => { return x }
        Option.none => { return GoAstNode.node_ident(value: GoIdent(NamePos: 0, Name: "", Obj: Option.none)) }
    }
}

function goast_inspect(node: GoAstNode, f: function(GoAstNode) -> boolean) {
    let mutable current = node
    goast_inspect_rec(node, f)
}

function goast_inspect_rec(node: GoAstNode, f: function(GoAstNode) -> boolean) {
    if not f(node) then { return }
    goast_walk_simple(node, f)
}

// Walk simple children by extracting them into a list.
function goast_children(n: GoAstNode) -> [GoAstNode] {
    let mutable out: [GoAstNode] = []
    when n is {
        GoAstNode.node_badExpr(value: x) => { }
        GoAstNode.node_ident(value: x) => { }
        GoAstNode.node_ellipsis(value: x) => { goast_push_opt(out, x.Elt) }
        GoAstNode.node_basicLit(value: x) => { }
        GoAstNode.node_funcLit(value: x) => { goast_push(out, GoAstNode.node_funcType(value: x.Type)); goast_push(out, GoAstNode.node_blockStmt(value: x.Body)) }
        GoAstNode.node_compositeLit(value: x) => {
            goast_push_opt(out, x.Type)
            let mutable i = 0
            while i < x.Elts.length() { out.push(x.Elts[i]); i += 1 }
        }
        GoAstNode.node_parenExpr(value: x) => { out.push(x.X) }
        GoAstNode.node_selectorExpr(value: x) => { out.push(x.X); out.push(GoAstNode.node_ident(value: x.Sel)) }
        GoAstNode.node_indexExpr(value: x) => { out.push(x.X); out.push(x.Index) }
        GoAstNode.node_indexListExpr(value: x) => {
            out.push(x.X)
            let mutable i = 0
            while i < x.Indices.length() { out.push(x.Indices[i]); i += 1 }
        }
        GoAstNode.node_sliceExpr(value: x) => {
            out.push(x.X)
            goast_push_opt(out, x.Low)
            goast_push_opt(out, x.High)
            goast_push_opt(out, x.Max)
        }
        GoAstNode.node_typeAssertExpr(value: x) => { out.push(x.X); goast_push_opt(out, x.Type) }
        GoAstNode.node_callExpr(value: x) => {
            out.push(x.Fun)
            let mutable i = 0
            while i < x.Args.length() { out.push(x.Args[i]); i += 1 }
        }
        GoAstNode.node_starExpr(value: x) => { out.push(x.X) }
        GoAstNode.node_unaryExpr(value: x) => { out.push(x.X) }
        GoAstNode.node_binaryExpr(value: x) => { out.push(x.X); out.push(x.Y) }
        GoAstNode.node_keyValueExpr(value: x) => { out.push(x.Key); out.push(x.Value) }
        GoAstNode.node_arrayType(value: x) => { goast_push_opt(out, x.Len); out.push(x.Elt) }
        GoAstNode.node_structType(value: x) => { goast_push_fields(out, x.Fields) }
        GoAstNode.node_funcType(value: x) => { goast_push_fieldlist(out, x.TypeParams); goast_push_fieldlist(out, Option.some(value: x.Params)); goast_push_fieldlist(out, x.Results) }
        GoAstNode.node_interfaceType(value: x) => { goast_push_fields(out, x.Methods) }
        GoAstNode.node_mapType(value: x) => { out.push(x.Key); out.push(x.Value) }
        GoAstNode.node_chanType(value: x) => { out.push(x.Value) }
        GoAstNode.node_badStmt(value: x) => { }
        GoAstNode.node_declStmt(value: x) => { out.push(x.Decl) }
        GoAstNode.node_emptyStmt(value: x) => { }
        GoAstNode.node_labeledStmt(value: x) => { out.push(GoAstNode.node_ident(value: x.Label)); out.push(x.Stmt) }
        GoAstNode.node_exprStmt(value: x) => { out.push(x.X) }
        GoAstNode.node_sendStmt(value: x) => { out.push(x.Chan); out.push(x.Value) }
        GoAstNode.node_incDecStmt(value: x) => { out.push(x.X) }
        GoAstNode.node_assignStmt(value: x) => {
            let mutable i = 0
            while i < x.Lhs.length() { out.push(x.Lhs[i]); i += 1 }
            i = 0
            while i < x.Rhs.length() { out.push(x.Rhs[i]); i += 1 }
        }
        GoAstNode.node_goStmt(value: x) => { out.push(x.Call) }
        GoAstNode.node_deferStmt(value: x) => { out.push(x.Call) }
        GoAstNode.node_returnStmt(value: x) => {
            let mutable i = 0
            while i < x.Results.length() { out.push(x.Results[i]); i += 1 }
        }
        GoAstNode.node_branchStmt(value: x) => { goast_push_ident_opt(out, x.Label) }
        GoAstNode.node_blockStmt(value: x) => {
            let mutable i = 0
            while i < x.List.length() { out.push(x.List[i]); i += 1 }
        }
        GoAstNode.node_ifStmt(value: x) => {
            goast_push_opt(out, x.Init)
            out.push(x.Cond)
            out.push(GoAstNode.node_blockStmt(value: x.Body))
            goast_push_opt(out, x.Else)
        }
        GoAstNode.node_caseClause(value: x) => {
            let mutable i = 0
            while i < x.List.length() { out.push(x.List[i]); i += 1 }
            i = 0
            while i < x.Body.length() { out.push(x.Body[i]); i += 1 }
        }
        GoAstNode.node_switchStmt(value: x) => {
            goast_push_opt(out, x.Init)
            goast_push_opt(out, x.Tag)
            out.push(GoAstNode.node_blockStmt(value: x.Body))
        }
        GoAstNode.node_typeSwitchStmt(value: x) => {
            goast_push_opt(out, x.Init)
            out.push(x.Assign)
            out.push(GoAstNode.node_blockStmt(value: x.Body))
        }
        GoAstNode.node_commClause(value: x) => {
            goast_push_opt(out, x.Comm)
            let mutable i = 0
            while i < x.Body.length() { out.push(x.Body[i]); i += 1 }
        }
        GoAstNode.node_selectStmt(value: x) => { out.push(GoAstNode.node_blockStmt(value: x.Body)) }
        GoAstNode.node_forStmt(value: x) => {
            goast_push_opt(out, x.Init)
            goast_push_opt(out, x.Cond)
            goast_push_opt(out, x.Post)
            out.push(GoAstNode.node_blockStmt(value: x.Body))
        }
        GoAstNode.node_rangeStmt(value: x) => {
            goast_push_opt(out, x.Key)
            goast_push_opt(out, x.Value)
            out.push(x.X)
            out.push(GoAstNode.node_blockStmt(value: x.Body))
        }
        GoAstNode.node_badDecl(value: x) => { }
        GoAstNode.node_genDecl(value: x) => {
            let mutable i = 0
            while i < x.Specs.length() { out.push(x.Specs[i]); i += 1 }
        }
        GoAstNode.node_funcDecl(value: x) => {
            goast_push_fieldlist(out, x.Recv)
            out.push(GoAstNode.node_ident(value: x.Name))
            out.push(GoAstNode.node_funcType(value: x.Type))
            when x.Body is {
                Option.some(value: b) => { out.push(GoAstNode.node_blockStmt(value: b)) }
                Option.none => { }
            }
        }
        GoAstNode.node_importSpec(value: x) => {
            goast_push_ident_opt(out, x.Name)
            out.push(GoAstNode.node_basicLit(value: x.Path))
        }
        GoAstNode.node_valueSpec(value: x) => {
            let mutable i = 0
            while i < x.Names.length() { out.push(GoAstNode.node_ident(value: x.Names[i])); i += 1 }
            goast_push_opt(out, x.Type)
            i = 0
            while i < x.Values.length() { out.push(x.Values[i]); i += 1 }
        }
        GoAstNode.node_typeSpec(value: x) => {
            out.push(GoAstNode.node_ident(value: x.Name))
            goast_push_fieldlist(out, x.TypeParams)
            out.push(x.Type)
        }
        GoAstNode.node_file(value: x) => {
            out.push(GoAstNode.node_ident(value: x.Name))
            let mutable i = 0
            while i < x.Decls.length() { out.push(x.Decls[i]); i += 1 }
        }
    }
    return out
}

function goast_push(mutable out: [GoAstNode], n: GoAstNode) {
    out.push(n)
}

function goast_push_opt(mutable out: [GoAstNode], opt: Option<GoAstNode>) {
    when opt is {
        Option.some(value: n) => { out.push(n) }
        Option.none => { }
    }
}

function goast_push_ident_opt(mutable out: [GoAstNode], opt: Option<GoIdent>) {
    when opt is {
        Option.some(value: id) => { out.push(GoAstNode.node_ident(value: id)) }
        Option.none => { }
    }
}

function goast_push_fields(mutable out: [GoAstNode], fl: GoFieldList) {
    let mutable i = 0
    while i < fl.List.length() {
        let f = fl.List[i]
        let mutable j = 0
        while j < f.Names.length() { out.push(GoAstNode.node_ident(value: f.Names[j])); j += 1 }
        goast_push_opt(out, f.Type)
        i += 1
    }
}

function goast_push_fieldlist(mutable out: [GoAstNode], opt: Option<GoFieldList>) {
    when opt is {
        Option.some(value: fl) => { goast_push_fields(out, fl) }
        Option.none => { }
    }
}

function goast_walk_simple(node: GoAstNode, f: function(GoAstNode) -> boolean) {
    let children = goast_children(node)
    let mutable i = 0
    while i < children.length() {
        goast_inspect_rec(children[i], f)
        i += 1
    }
}

function goast_walk_noop(v: function(GoAstNode) -> Option<GoAstNode>, n: GoAstNode) {
    goast_walk(v, n)
}

function goast_preorder(node: GoAstNode, f: function(GoAstNode) -> boolean) -> boolean {
    if not f(node) then { return false }
    let children = goast_children(node)
    let mutable i = 0
    while i < children.length() {
        if not goast_preorder(children[i], f) then { return false }
        i += 1
    }
    return true
}

function goast_preorder_stack(node: GoAstNode, stack: [GoAstNode], f: function(GoAstNode, [GoAstNode]) -> boolean) {
    goast_preorder_stack_rec(node, stack, f)
}

function goast_preorder_stack_rec(node: GoAstNode, stack: [GoAstNode], f: function(GoAstNode, [GoAstNode]) -> boolean) {
    let mutable saved: [GoAstNode] = []
    let mutable i = 0
    while i < stack.length() { saved.push(stack[i]); i += 1 }
    saved.push(node)
    if not f(node, saved) then { return }
    let children = goast_children(node)
    i = 0
    while i < children.length() {
        goast_preorder_stack_rec(children[i], stack, f)
        i += 1
    }
}

// --- Directives ---

function goast_parse_directive(text: string, slash: integer) -> Option<GoDirective> {
    if text.length() < 3 or text[0] != '/' or text[1] != '/' then { return Option.none }
    let mutable i = 2
    if i >= text.length() or text[i] != 'g' or i + 2 >= text.length() or text[i + 1] != 'o' or text[i + 2] != ':' then {
        return Option.none
    }
    i += 3
    let tool_start = i
    while i < text.length() and text[i] != ' ' and text[i] != '\t' { i += 1 }
    let tool = text[from tool_start until i]
    if tool.length() == 0 then { return Option.none }
    let name_start = i
    while i < text.length() and (text[i] == ' ' or text[i] == '\t') { i += 1 }
    let name_start2 = i
    while i < text.length() and text[i] != ' ' and text[i] != '\t' { i += 1 }
    let name = text[from name_start2 until i]
    let args_start = i
    while i < text.length() and (text[i] == ' ' or text[i] == '\t') { i += 1 }
    let args = text[from i until text.length()]
    return Option.some(value: GoDirective(Slash: slash, Tool: tool, Name: name, Args: args, ArgsPos: slash + i))
}

record GoDirectiveParseArgs {
    ok: boolean,
    args: [GoDirectiveArg],
}

function goast_directive_parse_args(d: GoDirective) -> GoDirectiveParseArgs {
    let text = d.Args
    let mutable args: [GoDirectiveArg] = []
    let mutable i = 0
    let mutable valid = true
    while i < text.length() {
        while i < text.length() and (text[i] == ' ' or text[i] == '\t') { i += 1 }
        if i >= text.length() then { break }
        let start = i
        let mutable mut_arg = new_string_builder()
        if text[i] == '"' or text[i] == '`' then {
            let quote = text[i]
            i += 1
            let mutable closed = false
            while i < text.length() and not closed {
                let ch = text[i]
                if quote == '"' and ch == '\\' and i + 1 < text.length() then {
                    mut_arg.append_char(text[i + 1])
                    i += 2
                } else if ch == quote then {
                    closed = true
                    i += 1
                } else {
                    mut_arg.append_char(ch)
                    i += 1
                }
            }
            if not closed then { valid = false }
        } else {
            while i < text.length() and text[i] != ' ' and text[i] != '\t' {
                mut_arg.append_char(text[i])
                i += 1
            }
        }
        args.push(GoDirectiveArg(Pos: d.ArgsPos + start, Arg: mut_arg.to_string()))
    }
    return GoDirectiveParseArgs(ok: valid, args: args)
}

// --- CommentMap ---

record GoCommentMapEntry {
    Node: GoAstNode,
    Groups: [GoCommentGroup],
}

record GoCommentMapData {
    Entries: [GoCommentMapEntry],
    Comments: [GoCommentGroup],
}

function goast_new_comment_map(node: GoAstNode, comments: [GoCommentGroup]) -> GoCommentMapData {
    let mutable entries: [GoCommentMapEntry] = []
    let mutable i = 0
    while i < comments.length() {
        let g = comments[i]
        let mutable best_kind = -1
        let mutable best_node = GoAstNode.node_ident(value: GoIdent(NamePos: 0, Name: "", Obj: Option.none))
        let children = goast_children(node)
        let mutable j = 0
        while j < children.length() {
            let c = children[j]
            if goast_end(c) <= goast_commentgroup_pos(g) then {
                if goast_end(c) >= best_kind then {
                    best_kind = goast_end(c)
                    best_node = c
                }
            }
            j += 1
        }
        entries.push(GoCommentMapEntry(Node: best_node, Groups: [g]))
        i += 1
    }
    return GoCommentMapData(Entries: entries, Comments: comments)
}

function goast_commentmap_string(cm: GoCommentMapData) -> string {
    let mutable out = "CommentMap {{"
    let mutable i = 0
    while i < cm.Entries.length() {
        out = out + "\n\t" + goast_obj_kind_string(i) + ": " + string(cm.Entries[i].Groups.length())
        i += 1
    }
    return out + "\n}}"
}

function goast_node_same(a: GoAstNode, b: GoAstNode) -> boolean {
    if goast_pos(a) != goast_pos(b) then { return false }
    if goast_end(a) != goast_end(b) then { return false }
    return goast_stringify_node(a) == goast_stringify_node(b)
}

function goast_commentmap_filter(cm: GoCommentMapData, node: GoAstNode) -> GoCommentMapData {
    let mutable nodes: [GoAstNode] = []
    goast_inspect(node, function(n: GoAstNode) -> boolean {
        nodes.push(n)
        return true
    })
    let mutable out: [GoCommentMapEntry] = []
    let mutable i = 0
    while i < cm.Entries.length() {
        let entry = cm.Entries[i]
        let mutable keep = false
        let mutable j = 0
        while j < nodes.length() {
            if goast_node_same(entry.Node, nodes[j]) then {
                keep = true
                break
            }
            j += 1
        }
        if keep then { out.push(entry) }
        i += 1
    }
    return GoCommentMapData(Entries: out, Comments: cm.Comments)
}

function goast_commentmap_update(cm: GoCommentMapData, node: GoAstNode, groups: [GoCommentGroup]) -> GoCommentMapData {
    let mutable out: [GoCommentMapEntry] = []
    let mutable i = 0
    while i < cm.Entries.length() {
        let entry = cm.Entries[i]
        if goast_node_same(entry.Node, node) then {
            let mutable merged: [GoCommentGroup] = []
            let mutable k = 0
            while k < entry.Groups.length() { merged.push(entry.Groups[k]); k += 1 }
            k = 0
            while k < groups.length() { merged.push(groups[k]); k += 1 }
            out.push(GoCommentMapEntry(Node: node, Groups: merged))
        } else {
            out.push(entry)
        }
        i += 1
    }
    let mutable all_comments: [GoCommentGroup] = []
    i = 0
    while i < out.length() {
        let g = out[i].Groups
        let mutable k = 0
        while k < g.length() { all_comments.push(g[k]); k += 1 }
        i += 1
    }
    return GoCommentMapData(Entries: out, Comments: all_comments)
}

// --- Filters ---

function goast_filter_comment_groups(groups: [GoCommentGroup], f: function(GoCommentGroup) -> boolean) -> [GoCommentGroup] {
    let mutable out: [GoCommentGroup] = []
    let mutable i = 0
    while i < groups.length() {
        if f(groups[i]) then { out.push(groups[i]) }
        i += 1
    }
    return out
}

function goast_not_nil_filter(kind: integer, name: string, value: GoAstNode) -> boolean {
    let mutable valid = false
    when value is {
        GoAstNode.node_ident(value: id) => { valid = id.Name != "" or id.NamePos != 0 }
        GoAstNode.node_basicLit(value: lit) => { valid = lit.Value != "" or lit.ValuePos != 0 }
        _ => { valid = true }
    }
    return valid
}

function goast_ident_ok(name: string, f: function(string) -> boolean) -> boolean {
    return f(name)
}

function goast_filter_decl_specs(decl: GoAstNode, f: function(string) -> boolean) -> (GoAstNode, boolean) {
    when decl is {
        GoAstNode.node_genDecl(value: gd) => {
            if gd.Tok == 75 then {
                // IMPORT token: import declarations are always removed by filters.
                return (decl, false)
            }
            let mutable specs: [GoAstNode] = []
            let mutable i = 0
            while i < gd.Specs.length() {
                let spec = gd.Specs[i]
                when spec is {
                    GoAstNode.node_valueSpec(value: vs) => {
                        let mutable names: [GoIdent] = []
                        let mutable k = 0
                        while k < vs.Names.length() {
                            if f(vs.Names[k].Name) then { names.push(vs.Names[k]) }
                            k += 1
                        }
                        if names.length() > 0 then {
                            let mutable copy = vs
                            copy.Names = names
                            specs.push(GoAstNode.node_valueSpec(value: copy))
                        }
                    }
                    GoAstNode.node_typeSpec(value: ts) => {
                        if f(ts.Name.Name) then { specs.push(spec) }
                    }
                    GoAstNode.node_importSpec(value: imp) => { }
                    _ => { }
                }
                i += 1
            }
            if specs.length() == 0 then { return (decl, false) }
            let mutable copy_gd = gd
            copy_gd.Specs = specs
            return (GoAstNode.node_genDecl(value: copy_gd), true)
        }
        GoAstNode.node_funcDecl(value: fd) => {
            if f(fd.Name.Name) then { return (decl, true) }
            return (decl, false)
        }
        _ => { return (decl, false) }
    }
    return (decl, false)
}

function goast_filter_decl(decl: GoAstNode, f: function(GoAstNode) -> boolean) -> boolean {
    return f(decl)
}

function goast_filter_file(file: GoAstFile, f: function(string) -> boolean) -> (GoAstFile, boolean) {
    let mutable decls: [GoAstNode] = []
    let mutable i = 0
    while i < file.Decls.length() {
        let (kept_decl, ok) = goast_filter_decl_specs(file.Decls[i], f)
        if ok then { decls.push(kept_decl) }
        i += 1
    }
    let mutable out = file
    out.Decls = decls
    return (out, decls.length() > 0)
}

function goast_filter_package(pkg: GoPackage, f: function(string) -> boolean) -> (GoPackage, boolean) {
    let mutable files: [GoAstNode] = []
    let mutable has_decls = false
    let mutable i = 0
    while i < pkg.Files.length() {
        when pkg.Files[i] is {
            GoAstNode.node_file(value: file) => {
                let (new_file, file_has_decls) = goast_filter_file(file, f)
                if file_has_decls then { has_decls = true }
                files.push(GoAstNode.node_file(value: new_file))
            }
            _ => { files.push(pkg.Files[i]) }
        }
        i += 1
    }
    let mutable out = pkg
    out.Files = files
    return (out, has_decls)
}

function goast_package_exports(pkg: GoPackage) -> boolean {
    let mutable ok = false
    let mutable i = 0
    while i < pkg.Files.length() {
        if goast_file_exports_node(pkg.Files[i]) then { ok = true }
        i += 1
    }
    return ok
}

function goast_file_exports_node(n: GoAstNode) -> boolean {
    when n is {
        GoAstNode.node_file(value: f) => {
            if f.Name.Name == "main" then { return false }
            let mutable i = 0
            while i < f.Decls.length() {
                when f.Decls[i] is {
                    GoAstNode.node_funcDecl(value: fd) => {
                        if goast_is_exported(fd.Name.Name) then { return true }
                        // method of exported receiver type
                        when fd.Recv is {
                            Option.some(value: rl) => {
                                if rl.List.length() > 0 then {
                                    when rl.List[0].Type is {
                                        Option.some(value: rt) => {
                                            let base = goast_unparen(rt)
                                            when base is {
                                                GoAstNode.node_starExpr(value: st) => {
                                                    let inner = goast_unparen(st.X)
                                                    when inner is {
                                                        GoAstNode.node_ident(value: id) => {
                                                            if goast_is_exported(id.Name) then { return true }
                                                        }
                                                        _ => { }
                                                    }
                                                }
                                                GoAstNode.node_ident(value: id) => {
                                                    if goast_is_exported(id.Name) then { return true }
                                                }
                                                _ => { }
                                            }
                                        }
                                        Option.none => { }
                                    }
                                }
                            }
                            Option.none => { }
                        }
                    }
                    GoAstNode.node_genDecl(value: gd) => {
                        let mutable j = 0
                        while j < gd.Specs.length() {
                            when gd.Specs[j] is {
                                GoAstNode.node_typeSpec(value: ts) => {
                                    if goast_is_exported(ts.Name.Name) then { return true }
                                }
                                GoAstNode.node_valueSpec(value: vs) => {
                                    let mutable k = 0
                                    while k < vs.Names.length() {
                                        if goast_is_exported(vs.Names[k].Name) then { return true }
                                        k += 1
                                    }
                                }
                                _ => { }
                            }
                            j += 1
                        }
                    }
                    _ => { }
                }
                i += 1
            }
            return false
        }
        _ => { return false }
    }
}

function goast_file_exports(file: GoAstFile) -> boolean {
    return goast_file_exports_node(GoAstNode.node_file(value: file))
}

function goast_merge_package_files(mode: integer, pkg: GoPackage, files: [GoAstFile]) -> GoPackage {
    let mutable out = pkg
    let mutable i = 0
    while i < files.length() {
        out.Files.push(GoAstNode.node_file(value: files[i]))
        i += 1
    }
    return out
}

function goast_import_path_text(quoted: string) -> string {
    let length = quoted.length()
    if length >= 2 and (quoted[0] == '"' or quoted[0] == '\'' or quoted[0] == '`') then {
        return quoted[from 1 until length - 1]
    }
    return quoted
}

function goast_import_node_path(node: GoAstNode) -> string {
    when node is {
        GoAstNode.node_importSpec(value: spec) => {
            return goast_import_path_text(spec.Path.Value)
        }
        _ => { return "" }
    }
}

function goast_sort_import_nodes(nodes: [GoAstNode]) -> [GoAstNode] {
    let mutable out: [GoAstNode] = []
    let mutable i = 0
    while i < nodes.length() {
        out.push(nodes[i])
        i += 1
    }
    let count = out.length()
    let mutable pass = 0
    while pass < count {
        let mutable j = 0
        let mutable changed = false
        while j + 1 < count {
            let left = goast_import_node_path(out[j])
            let right = goast_import_node_path(out[j + 1])
            if left > right then {
                let saved = out[j]
                out[j] = out[j + 1]
                out[j + 1] = saved
                changed = true
            }
            j += 1
        }
        if not changed then { break }
        pass += 1
    }
    // Remove adjacent duplicate import paths (Go SortImports deduplicates when
    // comments do not prevent it).
    let mutable deduped: [GoAstNode] = []
    i = 0
    while i < count {
        let mutable keep = true
        if i > 0 then {
            if goast_import_node_path(out[i]) == goast_import_node_path(out[i - 1]) then {
                keep = false
            }
        }
        if keep then { deduped.push(out[i]) }
        i += 1
    }
    return deduped
}

function goast_sort_imports(file: GoAstFile) -> GoAstFile {
    let mutable new_decls: [GoAstNode] = []
    let mutable collected: [GoAstNode] = []
    let mutable saw_import_decl = false
    let mutable i = 0
    while i < file.Decls.length() {
        let decl = file.Decls[i]
        let mutable handled = false
        when decl is {
            GoAstNode.node_genDecl(value: gd) => {
                if gd.Tok == gotoken.IMPORT then {
                    saw_import_decl = true
                    let sorted_specs = goast_sort_import_nodes(gd.Specs)
                    let new_gd = GoGenDecl(Doc: gd.Doc, TokPos: gd.TokPos, Tok: gd.Tok, Lparen: gd.Lparen, Specs: sorted_specs, Rparen: gd.Rparen)
                    new_decls.push(GoAstNode.node_genDecl(value: new_gd))
                    let mutable j = 0
                    while j < sorted_specs.length() {
                        collected.push(sorted_specs[j])
                        j += 1
                    }
                    handled = true
                }
            }
            _ => { }
        }
        if not handled then { new_decls.push(decl) }
        i += 1
    }
    let mutable new_imports: [GoAstNode] = []
    if saw_import_decl then {
        let mutable k = 0
        while k < collected.length() {
            new_imports.push(collected[k])
            k += 1
        }
    } else {
        new_imports = goast_sort_import_nodes(file.Imports)
    }
    return GoAstFile(
        Doc: file.Doc,
        Package: file.Package,
        Name: file.Name,
        Decls: new_decls,
        FileStart: file.FileStart,
        FileEnd: file.FileEnd,
        Scope: file.Scope,
        Imports: new_imports,
        Unresolved: file.Unresolved,
        Comments: file.Comments,
        GoVersion: file.GoVersion)
}

function goast_stringify(n: GoAstNode) -> string {
    return goast_stringify_node(n)
}

function goast_stringify_node(n: GoAstNode) -> string {
    when n is {
        GoAstNode.node_ident(value: x) => { return x.Name }
        GoAstNode.node_basicLit(value: x) => { return x.Value }
        GoAstNode.node_ellipsis(value: x) => {
            when x.Elt is {
                Option.some(value: e) => { return "..." + goast_stringify_node(e) }
                Option.none => { return "..." }
            }
        }
        GoAstNode.node_parenExpr(value: x) => { return "(" + goast_stringify_node(x.X) + ")" }
        GoAstNode.node_starExpr(value: x) => { return "*" + goast_stringify_node(x.X) }
        GoAstNode.node_unaryExpr(value: x) => { return gotoken.token_string(x.Op) + goast_stringify_node(x.X) }
        GoAstNode.node_binaryExpr(value: x) => {
            return goast_stringify_node(x.X) + " " + gotoken.token_string(x.Op) + " " + goast_stringify_node(x.Y)
        }
        GoAstNode.node_selectorExpr(value: x) => { return goast_stringify_node(x.X) + "." + x.Sel.Name }
        GoAstNode.node_callExpr(value: x) => {
            let mutable out = goast_stringify_node(x.Fun) + "("
            let mutable i = 0
            while i < x.Args.length() {
                if i > 0 then { out = out + ", " }
                out = out + goast_stringify_node(x.Args[i])
                i += 1
            }
            return out + ")"
        }
        GoAstNode.node_indexExpr(value: x) => { return goast_stringify_node(x.X) + "[" + goast_stringify_node(x.Index) + "]" }
        GoAstNode.node_sliceExpr(value: x) => {
            let mutable out = goast_stringify_node(x.X) + "["
            when x.Low is {
                Option.some(value: l) => { out = out + goast_stringify_node(l) }
                Option.none => { }
            }
            out = out + ":"
            when x.High is {
                Option.some(value: h) => { out = out + goast_stringify_node(h) }
                Option.none => { }
            }
            if x.Slice3 then {
                out = out + ":"
                when x.Max is {
                    Option.some(value: m) => { out = out + goast_stringify_node(m) }
                    Option.none => { }
                }
            }
            return out + "]"
        }
        GoAstNode.node_compositeLit(value: x) => {
            let mutable out = ""
            when x.Type is {
                Option.some(value: t) => { out = goast_stringify_node(t) }
                Option.none => { }
            }
            out = out + "{{"
            let mutable i = 0
            while i < x.Elts.length() {
                if i > 0 then { out = out + ", " }
                out = out + goast_stringify_node(x.Elts[i])
                i += 1
            }
            return out + "}}"
        }
        GoAstNode.node_keyValueExpr(value: x) => {
            return goast_stringify_node(x.Key) + ": " + goast_stringify_node(x.Value)
        }
        GoAstNode.node_typeAssertExpr(value: x) => {
            when x.Type is {
                Option.some(value: t) => { return goast_stringify_node(x.X) + ".(" + goast_stringify_node(t) + ")" }
                Option.none => { return goast_stringify_node(x.X) + ".(type)" }
            }
        }
        GoAstNode.node_funcLit(value: x) => {
            return "func" + goast_stringify_functype(x.Type) + " " + goast_stringify_block(x.Body)
        }
        GoAstNode.node_arrayType(value: x) => {
            let mutable len_text = ""
            when x.Len is {
                Option.some(value: l) => { len_text = goast_stringify_node(l) }
                Option.none => { }
            }
            return "[" + len_text + "]" + goast_stringify_node(x.Elt)
        }
        GoAstNode.node_structType(value: x) => {
            let mutable out = "struct {{"
            let mutable i = 0
            while i < x.Fields.List.length() {
                let f = x.Fields.List[i]
                out = out + "\n"
                let mutable j = 0
                while j < f.Names.length() {
                    if j > 0 then { out = out + ", " }
                    out = out + f.Names[j].Name
                    j += 1
                }
                if f.Names.length() > 0 then { out = out + " " }
                when f.Type is {
                    Option.some(value: t) => { out = out + goast_stringify_node(t) }
                    Option.none => { }
                }
                i += 1
            }
            return out + "\n}}"
        }
        GoAstNode.node_mapType(value: x) => {
            return "map[" + goast_stringify_node(x.Key) + "]" + goast_stringify_node(x.Value)
        }
        GoAstNode.node_chanType(value: x) => {
            let mutable prefix = "chan "
            if x.Dir == GOAST_RECV then { prefix = "<-chan " }
            return prefix + goast_stringify_node(x.Value)
        }
        GoAstNode.node_interfaceType(value: x) => {
            let mutable out = "interface {{"
            let mutable i = 0
            while i < x.Methods.List.length() {
                let f = x.Methods.List[i]
                out = out + "\n"
                let mutable j = 0
                while j < f.Names.length() {
                    if j > 0 then { out = out + ", " }
                    out = out + f.Names[j].Name
                    j += 1
                }
                if f.Names.length() > 0 then { out = out + " " }
                when f.Type is {
                    Option.some(value: t) => { out = out + goast_stringify_node(t) }
                    Option.none => { }
                }
                i += 1
            }
            return out + "\n}}"
        }
        GoAstNode.node_funcType(value: x) => { return "func" + goast_stringify_functype(x) }
        _ => { return "" }
    }
}

function goast_stringify_functype(ft: GoFuncType) -> string {
    let mutable out = "("
    let mutable i = 0
    while i < ft.Params.List.length() {
        if i > 0 then { out = out + ", " }
        let f = ft.Params.List[i]
        let mutable j = 0
        while j < f.Names.length() {
            out = out + f.Names[j].Name + " "
            j += 1
        }
        when f.Type is {
            Option.some(value: t) => { out = out + goast_stringify_node(t) }
            Option.none => { }
        }
        i += 1
    }
    out = out + ")"
    when ft.Results is {
        Option.some(value: r) => {
            if r.List.length() == 1 and r.List[0].Names.length() == 0 then {
                out = out + " "
                when r.List[0].Type is {
                    Option.some(value: t) => { out = out + goast_stringify_node(t) }
                    Option.none => { }
                }
            } else {
                out = out + " ("
                let mutable k = 0
                while k < r.List.length() {
                    if k > 0 then { out = out + ", " }
                    when r.List[k].Type is {
                        Option.some(value: t) => { out = out + goast_stringify_node(t) }
                        Option.none => { }
                    }
                    k += 1
                }
                out = out + ")"
            }
        }
        Option.none => { }
    }
    return out
}

function goast_stringify_block(b: GoBlockStmt) -> string {
    let mutable out = "{{"
    let mutable i = 0
    while i < b.List.length() {
        out = out + "; " + goast_stringify_node(b.List[i])
        i += 1
    }
    return out + "}}"
}

function goast_fprint(n: GoAstNode) -> string {
    return goast_stringify_node(n)
}

function goast_print(n: GoAstNode) -> string {
    return goast_stringify_node(n)
}

function goast_is_generated(file: GoAstFile) -> boolean {
    let mutable i = 0
    while i < file.Comments.length() {
        let text = goast_comment_text(file.Comments[i])
        let mutable j = 0
        let mutable found = false
        while j + 9 <= text.length() {
            if text[from j until j + 9] == "Code gene" then { found = true }
            j += 1
        }
        if found then { return true }
        i += 1
    }
    return false
}

// X standard library: Go source printer (module goprinter)
//
// Implements Go's go/printer package surface over the goast AST: Config
// (Mode/Tabwidth/Indent), CommentedNode, mode flags RawFormat/TabIndent/
// UseSpaces/SourcePos, and Fprint for files, declarations, statements,
// expressions and types.

module goprinter

import goast
import gotoken
import strings

alias GoPrinterMode = integer

constant GOPRINTER_RAWFORMAT = 1
constant GOPRINTER_TABINDENT = 2
constant GOPRINTER_USESPACES = 4
constant GOPRINTER_SOURCEPOS = 8

record GoPrinterConfig {
    mode: integer,
    tabwidth: integer,
    indent: integer,
}

record GoCommentedNode {
    comments: [GoCommentGroup],
    node: GoAstNode,
}

function goprinter_default_config() -> GoPrinterConfig {
    return GoPrinterConfig(mode: 0, tabwidth: 8, indent: 0)
}

function goprinter_repeat(text: string, count: integer) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < count {
        out.append(text)
        i += 1
    }
    return out.to_string()
}

function goprinter_unit(config: GoPrinterConfig) -> string {
    let width = config.tabwidth
    if width <= 0 then {
        if (config.mode & GOPRINTER_USESPACES) != 0 then { return "        " }
        return "\t"
    }
    if (config.mode & GOPRINTER_USESPACES) != 0 then { return goprinter_repeat(" ", width) }
    return "\t"
}

function goprinter_indent(config: GoPrinterConfig, level: integer) -> string {
    let mutable out = goprinter_repeat(goprinter_unit(config), level)
    if config.indent > 0 then {
        out = out + goprinter_repeat(" ", config.indent)
    }
    return out
}

function goprinter_comment_lines(config: GoPrinterConfig, level: integer, text: string) -> string {
    let lines = strings.split(text, "\n")
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < lines.length() {
        out.append(goprinter_indent(config, level) + lines[i] + "\n")
        i += 1
    }
    return out.to_string()
}

function goprinter_comment_group(config: GoPrinterConfig, level: integer, group: GoCommentGroup) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < group.List.length() {
        out.append(goprinter_comment_lines(config, level, group.List[i].Text))
        i += 1
    }
    return out.to_string()
}

function goprinter_opt_doc(config: GoPrinterConfig, level: integer, doc: Option<GoCommentGroup>) -> string {
    let mutable out = ""
    when doc is {
        Option.some(value: g) => { out = goprinter_comment_group(config, level, g) }
        Option.none => { }
    }
    return out
}

function goprinter_expr(n: GoAstNode) -> string {
    return goast.stringify(n)
}

function goprinter_opt_expr(n: Option<GoAstNode>) -> string {
    let mutable out = ""
    when n is {
        Option.some(value: x) => { out = goprinter_expr(x) }
        Option.none => { }
    }
    return out
}

function goprinter_ident_names(names: [GoIdent]) -> string {
    let mutable out = ""
    let mutable i = 0
    while i < names.length() {
        if i > 0 then { out = out + ", " }
        out = out + names[i].Name
        i += 1
    }
    return out
}

function goprinter_expr_list(items: [GoAstNode]) -> string {
    let mutable out = ""
    let mutable i = 0
    while i < items.length() {
        if i > 0 then { out = out + ", " }
        out = out + goprinter_expr(items[i])
        i += 1
    }
    return out
}

function goprinter_field_list(fl: GoFieldList) -> string {
    let mutable out = "("
    let mutable i = 0
    while i < fl.List.length() {
        if i > 0 then { out = out + ", " }
        let f = fl.List[i]
        if f.Names.length() > 0 then {
            out = out + goprinter_ident_names(f.Names) + " "
        }
        out = out + goprinter_opt_expr(f.Type)
        i += 1
    }
    return out + ")"
}

function goprinter_field_list_with_parens(fl: GoFieldList) -> string {
    return goprinter_field_list(fl)
}

function goprinter_block(config: GoPrinterConfig, block: GoBlockStmt, level: integer) -> string {
    let mutable out = new_string_builder()
    out.append("{{\n")
    let mutable i = 0
    while i < block.List.length() {
        let text = goprinter_stmt(config, block.List[i], level + 1)
        if text.length() > 0 then {
            out.append(goprinter_indent(config, level + 1) + text + "\n")
        }
        i += 1
    }
    out.append(goprinter_indent(config, level) + "}}")
    return out.to_string()
}

function goprinter_tok(tok: integer) -> string {
    return gotoken.token_string(tok)
}

function goprinter_stmt(config: GoPrinterConfig, n: GoAstNode, level: integer) -> string {
    when n is {
        GoAstNode.node_exprStmt(value: x) => { return goprinter_expr(x.X) }
        GoAstNode.node_sendStmt(value: x) => { return goprinter_expr(x.Chan) + " <- " + goprinter_expr(x.Value) }
        GoAstNode.node_incDecStmt(value: x) => { return goprinter_expr(x.X) + goprinter_tok(x.Tok) }
        GoAstNode.node_assignStmt(value: x) => {
            return goprinter_expr_list(x.Lhs) + " " + goprinter_tok(x.Tok) + " " + goprinter_expr_list(x.Rhs)
        }
        GoAstNode.node_goStmt(value: x) => { return "go " + goprinter_expr(x.Call) }
        GoAstNode.node_deferStmt(value: x) => { return "defer " + goprinter_expr(x.Call) }
        GoAstNode.node_returnStmt(value: x) => {
            if x.Results.length() == 0 then { return "return" }
            return "return " + goprinter_expr_list(x.Results)
        }
        GoAstNode.node_branchStmt(value: x) => {
            let mutable out = goprinter_tok(x.Tok)
            when x.Label is {
                Option.some(value: l) => { out = out + " " + l.Name }
                Option.none => { }
            }
            return out
        }
        GoAstNode.node_blockStmt(value: x) => { return goprinter_block(config, x, level) }
        GoAstNode.node_labeledStmt(value: x) => {
            return x.Label.Name + ":\n" + goprinter_indent(config, level) + goprinter_stmt(config, x.Stmt, level)
        }
        GoAstNode.node_declStmt(value: x) => { return goprinter_decl(config, x.Decl, level) }
        GoAstNode.node_emptyStmt(value: x) => { return "" }
        GoAstNode.node_badStmt(value: x) => { return "" }
        GoAstNode.node_ifStmt(value: x) => { return goprinter_if(config, x, level) }
        GoAstNode.node_switchStmt(value: x) => { return goprinter_switch(config, x, level) }
        GoAstNode.node_typeSwitchStmt(value: x) => { return goprinter_type_switch(config, x, level) }
        GoAstNode.node_selectStmt(value: x) => {
            return "select " + goprinter_block(config, x.Body, level)
        }
        GoAstNode.node_forStmt(value: x) => { return goprinter_for(config, x, level) }
        GoAstNode.node_rangeStmt(value: x) => { return goprinter_range(config, x, level) }
        _ => { return goprinter_expr(n) }
    }
}

function goprinter_if(config: GoPrinterConfig, x: GoIfStmt, level: integer) -> string {
    let mutable out = "if "
    when x.Init is {
        Option.some(value: init_stmt) => {
            out = out + goprinter_stmt(config, init_stmt, level) + "; "
        }
        Option.none => { }
    }
    out = out + goprinter_expr(x.Cond) + " " + goprinter_block(config, x.Body, level)
    when x.Else is {
        Option.some(value: else_node) => {
            when else_node is {
                GoAstNode.node_ifStmt(value: elif) => {
                    out = out + " else " + goprinter_if(config, elif, level)
                }
                GoAstNode.node_blockStmt(value: blk) => {
                    out = out + " else " + goprinter_block(config, blk, level)
                }
                _ => { out = out + " else " + goprinter_stmt(config, else_node, level) }
            }
        }
        Option.none => { }
    }
    return out
}

function goprinter_clause_body(config: GoPrinterConfig, body: [GoAstNode], level: integer) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < body.length() {
        let text = goprinter_stmt(config, body[i], level)
        if text.length() > 0 then {
            out.append("\n" + goprinter_indent(config, level) + text)
        }
        i += 1
    }
    return out.to_string()
}

function goprinter_block_contents(config: GoPrinterConfig, block: GoBlockStmt, level: integer) -> string {
    let mutable out = new_string_builder()
    out.append("{{\n")
    let mutable i = 0
    while i < block.List.length() {
        let stmt = block.List[i]
        let printed = goprinter_stmt(config, stmt, level + 1)
        if printed.length() > 0 then {
            if strings.contains(printed, "\n") then {
                out.append(goprinter_indent(config, level + 1) + printed + "\n")
            } else {
                out.append(goprinter_indent(config, level + 1) + printed + "\n")
            }
        }
        i += 1
    }
    out.append(goprinter_indent(config, level) + "}}")
    return out.to_string()
}

function goprinter_switch(config: GoPrinterConfig, x: GoSwitchStmt, level: integer) -> string {
    let mutable out = "switch "
    when x.Init is {
        Option.some(value: init_stmt) => { out = out + goprinter_stmt(config, init_stmt, level) + "; " }
        Option.none => { }
    }
    when x.Tag is {
        Option.some(value: tag) => { out = out + goprinter_expr(tag) + " " }
        Option.none => { }
    }
    out = out + goprinter_block_contents(config, x.Body, level)
    return out
}

function goprinter_type_switch(config: GoPrinterConfig, x: GoTypeSwitchStmt, level: integer) -> string {
    let mutable out = "switch "
    when x.Init is {
        Option.some(value: init_stmt) => { out = out + goprinter_stmt(config, init_stmt, level) + "; " }
        Option.none => { }
    }
    out = out + goprinter_stmt(config, x.Assign, level) + " " + goprinter_block_contents(config, x.Body, level)
    return out
}

function goprinter_for(config: GoPrinterConfig, x: GoForStmt, level: integer) -> string {
    let mutable out = "for "
    let mutable has_init = false
    let mutable has_cond = false
    let mutable has_post = false
    when x.Init is {
        Option.some(value: init_stmt) => { has_init = true }
        Option.none => { }
    }
    when x.Cond is {
        Option.some(value: cond) => { has_cond = true }
        Option.none => { }
    }
    when x.Post is {
        Option.some(value: post) => { has_post = true }
        Option.none => { }
    }
    if has_init or has_post then {
        when x.Init is {
            Option.some(value: init_stmt) => { out = out + goprinter_stmt(config, init_stmt, level) }
            Option.none => { }
        }
        out = out + "; "
        when x.Cond is {
            Option.some(value: cond) => { out = out + goprinter_expr(cond) }
            Option.none => { }
        }
        out = out + "; "
        when x.Post is {
            Option.some(value: post) => { out = out + goprinter_stmt(config, post, level) }
            Option.none => { }
        }
        out = out + " "
    } else if has_cond then {
        when x.Cond is {
            Option.some(value: cond) => { out = out + goprinter_expr(cond) + " " }
            Option.none => { }
        }
    }
    out = out + goprinter_block_contents(config, x.Body, level)
    return out
}

function goprinter_range(config: GoPrinterConfig, x: GoRangeStmt, level: integer) -> string {
    let mutable out = "for "
    let mutable has_key = false
    let mutable has_value = false
    when x.Key is {
        Option.some(value: key) => { has_key = true }
        Option.none => { }
    }
    when x.Value is {
        Option.some(value: val) => { has_value = true }
        Option.none => { }
    }
    if has_key then {
        when x.Key is {
            Option.some(value: key) => { out = out + goprinter_expr(key) }
            Option.none => { }
        }
        if has_value then {
            when x.Value is {
                Option.some(value: val) => { out = out + ", " + goprinter_expr(val) }
                Option.none => { }
            }
        }
        out = out + " " + goprinter_tok(x.Tok) + " "
    }
    out = out + "range " + goprinter_expr(x.X) + " " + goprinter_block_contents(config, x.Body, level)
    return out
}

function goprinter_case_body(config: GoPrinterConfig, body: [GoAstNode], level: integer) -> string {
    return goprinter_clause_body(config, body, level + 1)
}

function goprinter_decl(config: GoPrinterConfig, n: GoAstNode, level: integer) -> string {
    when n is {
        GoAstNode.node_genDecl(value: x) => { return goprinter_gen_decl(config, x, level) }
        GoAstNode.node_funcDecl(value: x) => { return goprinter_func_decl(config, x, level) }
        _ => { return goprinter_expr(n) }
    }
}

function goprinter_gen_decl(config: GoPrinterConfig, x: GoGenDecl, level: integer) -> string {
    let mutable out = goprinter_opt_doc(config, level, x.Doc)
    let keyword = goprinter_tok(x.Tok)
    if x.Lparen != 0 then {
        out = out + goprinter_indent(config, level) + keyword + " (\n"
        let mutable i = 0
        while i < x.Specs.length() {
            out = out + goprinter_spec(config, x.Specs[i], level + 1)
            i += 1
        }
        out = out + goprinter_indent(config, level) + ")"
    } else if x.Specs.length() > 0 then {
        out = out + goprinter_indent(config, level) + keyword + " " + goprinter_spec_inline(config, x.Specs[0])
    } else {
        out = out + goprinter_indent(config, level) + keyword
    }
    return out
}

function goprinter_spec_inline(config: GoPrinterConfig, n: GoAstNode) -> string {
    when n is {
        GoAstNode.node_importSpec(value: x) => { return goprinter_import_spec(x) }
        GoAstNode.node_valueSpec(value: x) => { return goprinter_value_spec(x) }
        GoAstNode.node_typeSpec(value: x) => { return goprinter_type_spec(x) }
        _ => { return goprinter_expr(n) }
    }
}

function goprinter_spec(config: GoPrinterConfig, n: GoAstNode, level: integer) -> string {
    when n is {
        GoAstNode.node_importSpec(value: x) => {
            return goprinter_opt_doc(config, level, x.Doc) + goprinter_indent(config, level) + goprinter_import_spec(x) + "\n"
        }
        GoAstNode.node_valueSpec(value: x) => {
            return goprinter_opt_doc(config, level, x.Doc) + goprinter_indent(config, level) + goprinter_value_spec(x) + "\n"
        }
        GoAstNode.node_typeSpec(value: x) => {
            return goprinter_opt_doc(config, level, x.Doc) + goprinter_indent(config, level) + goprinter_type_spec(x) + "\n"
        }
        _ => { return goprinter_indent(config, level) + goprinter_expr(n) + "\n" }
    }
}

function goprinter_import_spec(x: GoImportSpec) -> string {
    let mutable out = ""
    when x.Name is {
        Option.some(value: name) => { out = name.Name + " " }
        Option.none => { }
    }
    return out + x.Path.Value
}

function goprinter_value_spec(x: GoValueSpec) -> string {
    let mutable out = goprinter_ident_names(x.Names)
    when x.Type is {
        Option.some(value: t) => { out = out + " " + goprinter_expr(t) }
        Option.none => { }
    }
    if x.Values.length() > 0 then {
        out = out + " = " + goprinter_expr_list(x.Values)
    }
    return out
}

function goprinter_type_spec(x: GoTypeSpec) -> string {
    let mutable out = x.Name.Name
    when x.TypeParams is {
        Option.some(value: tp) => { out = out + goprinter_field_list(tp) }
        Option.none => { }
    }
    if x.Assign != 0 then {
        out = out + " = " + goprinter_expr(x.Type)
    } else {
        out = out + " " + goprinter_expr(x.Type)
    }
    return out
}

function goprinter_func_decl(config: GoPrinterConfig, x: GoFuncDecl, level: integer) -> string {
    let mutable out = goprinter_opt_doc(config, level, x.Doc)
    out = out + goprinter_indent(config, level) + "func "
    when x.Recv is {
        Option.some(value: recv) => { out = out + goprinter_field_list(recv) + " " }
        Option.none => { }
    }
    out = out + x.Name.Name
    let ft_node = GoAstNode.node_funcType(value: x.Type)
    let mutable ft_text = goprinter_expr(ft_node)
    if strings.starts_with(ft_text, "func") then {
        ft_text = ft_text[from 4 until ft_text.length()]
    }
    out = out + ft_text
    when x.Body is {
        Option.some(value: body) => { out = out + " " + goprinter_block(config, body, level) }
        Option.none => { }
    }
    return out
}

function goprinter_file_with(config: GoPrinterConfig, file: GoAstFile, level: integer) -> string {
    let mutable out = new_string_builder()
    when file.Doc is {
        Option.some(value: doc) => { out.append(goprinter_comment_group(config, level, doc)) }
        Option.none => { }
    }
    out.append(goprinter_indent(config, level) + "package " + file.Name.Name + "\n")
    let mutable i = 0
    while i < file.Decls.length() {
        let printed = goprinter_decl(config, file.Decls[i], level)
        if printed.length() > 0 then {
            out.append("\n" + printed)
            if not strings.ends_with(printed, "\n") then { out.append("\n") }
        }
        i += 1
    }
    return out.to_string()
}

function goprinter_fprint(config: GoPrinterConfig, node: GoAstNode) -> string {
    when node is {
        GoAstNode.node_file(value: file) => { return goprinter_file_with(config, file, 0) }
        GoAstNode.node_funcDecl(value: fd) => { return goprinter_func_decl(config, fd, 0) }
        GoAstNode.node_genDecl(value: gd) => { return goprinter_gen_decl(config, gd, 0) }
        _ => { return goprinter_stmt(config, node, 0) }
    }
}

function goprinter_config_fprint(config: GoPrinterConfig, node: GoAstNode) -> string {
    return goprinter_fprint(config, node)
}

function goprinter_print(node: GoAstNode) -> string {
    return goprinter_fprint(goprinter_default_config(), node)
}

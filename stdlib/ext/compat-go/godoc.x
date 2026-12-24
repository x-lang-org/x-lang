// X standard library: Go go/doc documentation extraction (module godoc)
//
// Extracts package documentation from goast syntax trees: package doc and
// imports, const/var Values, Types with associated methods and funcs, Funcs,
// Notes (MARKER(uid): body) and RunExample-style examples from test files.
// Also implements Synopsis, ToText/ToHTML via doccomment, IsPredeclared,
// IllegalPrefixes and Package formatting/filtering methods.

module godoc

import doccomment
import errors
import goast
import gotoken
import strings
import unicode

alias GoDocMode = integer
alias GoDocFilter = function(string) -> boolean

constant GODOC_ALLDECLS = 1
constant GODOC_ALLMETHODS = 2
constant GODOC_PRESERVEAST = 4

record GoDocExample {
    name: string,
    suffix: string,
    doc: string,
    code: Option<GoAstNode>,
    play: Option<GoAstFile>,
    comments: [GoCommentGroup],
    output: string,
    unordered: boolean,
    empty_output: boolean,
    order: integer,
}

record GoDocFunc {
    doc: string,
    name: string,
    decl: Option<GoAstNode>,
    recv: string,
    orig: string,
    level: integer,
    examples: [GoDocExample],
}

record GoDocType {
    doc: string,
    name: string,
    decl: Option<GoAstNode>,
    consts: [GoDocValue],
    vars: [GoDocValue],
    funcs: [GoDocFunc],
    methods: [GoDocFunc],
    examples: [GoDocExample],
}

record GoDocValue {
    doc: string,
    names: [string],
    decl: Option<GoAstNode>,
}

record GoDocNote {
    pos: integer,
    end: integer,
    uid: string,
    body: string,
}

record GoDocNoteGroup {
    marker: string,
    notes: [GoDocNote],
}

record GoDocPackage {
    doc: string,
    name: string,
    import_path: string,
    imports: [string],
    filenames: [string],
    notes: [GoDocNoteGroup],
    bugs: [string],
    consts: [GoDocValue],
    types: [GoDocType],
    vars: [GoDocValue],
    funcs: [GoDocFunc],
    examples: [GoDocExample],
}

function godoc_opt_doc_text(doc: Option<GoCommentGroup>) -> string {
    let mutable out = ""
    when doc is {
        Option.some(value: g) => { out = strings.trim(goast.comment_text(g)) }
        Option.none => { }
    }
    return out
}

function godoc_empty_package(import_path: string) -> GoDocPackage {
    return GoDocPackage(doc: "", name: "", import_path: import_path, imports: [], filenames: [], notes: [], bugs: [], consts: [], types: [], vars: [], funcs: [], examples: [])
}

function godoc_strings_contains(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then { return true }
        i += 1
    }
    return false
}

function godoc_unquote(value: string) -> string {
    if value.length() >= 2 and value[0] == '"' and value[value.length() - 1] == '"' then {
        return value[from 1 until value.length() - 1]
    }
    if value.length() >= 2 and value[0] == '`' and value[value.length() - 1] == '`' then {
        return value[from 1 until value.length() - 1]
    }
    return value
}

function godoc_recv_string(recv: GoFieldList) -> string {
    if recv.List.length() == 0 then { return "" }
    let field = recv.List[0]
    when field.Type is {
        Option.some(value: t) => { return goast.stringify(t) }
        Option.none => { return "" }
    }
    return ""
}

function godoc_base_type_name(recv: string) -> string {
    let mutable text = recv
    if text.length() > 0 and text[0] == '*' then {
        text = text[from 1 until text.length()]
    }
    let mutable end = text.length()
    let mutable i = 0
    while i < text.length() {
        if text[i] == '[' then {
            end = i
            i = text.length()
        } else {
            i += 1
        }
    }
    return text[from 0 until end]
}

function godoc_attach_method(types: [GoDocType], base: string, method: GoDocFunc) -> [GoDocType] {
    let mutable out = types
    let mutable i = 0
    let mutable done = false
    while i < out.length() and not done {
        if out[i].name == base then {
            let mutable methods = out[i].methods
            methods.push(method)
            out[i].methods = methods
            done = true
        }
        i += 1
    }
    return out
}

function godoc_exported(names: [string]) -> boolean {
    let mutable i = 0
    while i < names.length() {
        if goast.is_exported(names[i]) then { return true }
        i += 1
    }
    return false
}

function godoc_ident_list(names: [GoIdent]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < names.length() {
        out.push(names[i].Name)
        i += 1
    }
    return out
}

function godoc_note_at_comment(comment: GoComment, mutable marker_out: [string]) -> Option<GoDocNote> {
    let mutable text = comment.Text
    if strings.starts_with(text, "//") then {
        text = text[from 2 until text.length()]
    } else {
        return Option.none
    }
    text = strings.trim_start(text)
    let mutable i = 0
    while i < text.length() and text[i] >= 'A' and text[i] <= 'Z' {
        i += 1
    }
    if i < 2 then { return Option.none }
    if i >= text.length() or text[i] != '(' then { return Option.none }
    let marker = text[from 0 until i]
    let mutable close = i + 1
    while close < text.length() and text[close] != ')' {
        close += 1
    }
    if close >= text.length() then { return Option.none }
    let uid = text[from i + 1 until close]
    if uid.length() == 0 then { return Option.none }
    let mutable rest = strings.trim_start(text[from close + 1 until text.length()])
    if rest.length() > 0 and rest[0] == ':' then {
        rest = strings.trim(rest[from 1 until rest.length()])
    }
    marker_out.push(marker)
    return Option.some(value: GoDocNote(pos: comment.Slash, end: comment.Slash + comment.Text.length(), uid: uid, body: rest))
}

function godoc_record_note(notes: [GoDocNoteGroup], marker: string, note: GoDocNote) -> [GoDocNoteGroup] {
    let mutable out = notes
    let mutable i = 0
    let mutable found = false
    while i < out.length() and not found {
        if out[i].marker == marker then {
            let mutable group = out[i].notes
            group.push(note)
            out[i].notes = group
            found = true
        }
        i += 1
    }
    if not found then {
        let mutable group: [GoDocNote] = []
        group.push(note)
        out.push(GoDocNoteGroup(marker: marker, notes: group))
    }
    return out
}

function godoc_scan_notes(comments: [GoCommentGroup], notes: [GoDocNoteGroup]) -> [GoDocNoteGroup] {
    let mutable out = notes
    let mutable i = 0
    while i < comments.length() {
        let mutable j = 0
        while j < comments[i].List.length() {
            let mutable markers: [string] = []
            let parsed = godoc_note_at_comment(comments[i].List[j], markers)
            when parsed is {
                Option.some(value: note) => {
                    out = godoc_record_note(out, markers[0], note)
                }
                Option.none => { }
            }
            j += 1
        }
        i += 1
    }
    return out
}

function godoc_bugs_from_notes(notes: [GoDocNoteGroup]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < notes.length() {
        if notes[i].marker == "BUG" then {
            let mutable j = 0
            while j < notes[i].notes.length() {
                out.push(notes[i].notes[j].body)
                j += 1
            }
        }
        i += 1
    }
    return out
}

function godoc_extract_examples(files: [GoAstFile], order_start: integer) -> [GoDocExample] {
    let mutable out: [GoDocExample] = []
    let mutable order = order_start
    let mutable f = 0
    while f < files.length() {
        let file = files[f]
        let mutable d = 0
        while d < file.Decls.length() {
            when file.Decls[d] is {
                GoAstNode.node_funcDecl(value: fd) => {
                    if strings.starts_with(fd.Name.Name, "Example") then {
                        let after = fd.Name.Name[from 7 until fd.Name.Name.length()]
                        let mutable suffix = ""
                        let mutable name = after
                        let sep = strings.index_char(after, '_')
                        when sep is {
                            Option.some(value: idx) => {
                                name = after[from 0 until idx]
                                suffix = after[from idx + 1 until after.length()]
                            }
                            Option.none => { }
                        }
                        let doc = godoc_opt_doc_text(fd.Doc)
                        let mutable code: Option<GoAstNode> = Option.none
                        when fd.Body is {
                            Option.some(value: body) => { code = Option.some(value: GoAstNode.node_blockStmt(value: body)) }
                            Option.none => { }
                        }
                        let mutable output = ""
                        let lines = strings.split(doc, "\n")
                        let mutable li = 0
                        let mutable collecting = false
                        while li < lines.length() {
                            if strings.starts_with(strings.trim(lines[li]), "Output:") then {
                                collecting = true
                                output = strings.trim(lines[li][from 7 until lines[li].length()])
                            } else if collecting then {
                                output = output + "\n" + lines[li]
                            }
                            li += 1
                        }
                        let mutable comments: [GoCommentGroup] = []
                        if file.Comments.length() > 0 then {
                            comments.push(file.Comments[0])
                        }
                        out.push(GoDocExample(name: name, suffix: suffix, doc: doc, code: code, play: Option.none, comments: comments, output: strings.trim(output), unordered: false, empty_output: false, order: order))
                        order += 1
                    }
                }
                _ => { }
            }
            d += 1
        }
        f += 1
    }
    return out
}

function godoc_examples(test_files: [GoAstFile]) -> [GoDocExample] {
    return godoc_extract_examples(test_files, 0)
}

function godoc_build_package(files: [GoAstFile], import_path: string, mode: integer) -> GoDocPackage {
    let mutable pkg = godoc_empty_package(import_path)
    let all_decls = (mode & GODOC_ALLDECLS) != 0
    let mutable f = 0
    while f < files.length() {
        let file = files[f]
        if f == 0 then {
            pkg.name = file.Name.Name
        }
        when file.Doc is {
            Option.some(value: doc_group) => {
                if pkg.doc.length() == 0 then {
                    pkg.doc = strings.trim(goast.comment_text(doc_group))
                }
            }
            Option.none => { }
        }
        let mutable imp_idx = 0
        while imp_idx < file.Imports.length() {
            when file.Imports[imp_idx] is {
                GoAstNode.node_importSpec(value: spec) => {
                    let path_value = godoc_unquote(spec.Path.Value)
                    if not godoc_strings_contains(pkg.imports, path_value) then {
                        pkg.imports.push(path_value)
                    }
                }
                _ => { }
            }
            imp_idx += 1
        }
        let mutable d = 0
        while d < file.Decls.length() {
            when file.Decls[d] is {
                GoAstNode.node_funcDecl(value: fd) => {
                    let mutable is_method = false
                    let mutable recv_text = ""
                    when fd.Recv is {
                        Option.some(value: recv) => {
                            is_method = true
                            recv_text = godoc_recv_string(recv)
                        }
                        Option.none => { }
                    }
                    let exported = goast.is_exported(fd.Name.Name)
                    if all_decls or exported then {
                        let mutable examples_here: [GoDocExample] = []
                        let fn = GoDocFunc(doc: godoc_opt_doc_text(fd.Doc), name: fd.Name.Name, decl: Option.some(value: GoAstNode.node_funcDecl(value: fd)), recv: recv_text, orig: recv_text, level: 0, examples: examples_here)
                        if is_method then {
                            let base = godoc_base_type_name(recv_text)
                            pkg.types = godoc_attach_method(pkg.types, base, fn)
                        } else {
                            pkg.funcs.push(fn)
                        }
                    }
                }
                GoAstNode.node_genDecl(value: gd) => {
                    let tok = gd.Tok
                    if tok == gotoken.TYPE then {
                        let mutable si = 0
                        while si < gd.Specs.length() {
                            when gd.Specs[si] is {
                                GoAstNode.node_typeSpec(value: ts) => {
                                    if all_decls or goast.is_exported(ts.Name.Name) then {
                                        let mutable doc = godoc_opt_doc_text(ts.Doc)
                                        if doc.length() == 0 then { doc = godoc_opt_doc_text(gd.Doc) }
                                        pkg.types.push(GoDocType(doc: doc, name: ts.Name.Name, decl: Option.some(value: GoAstNode.node_genDecl(value: gd)), consts: [], vars: [], funcs: [], methods: [], examples: []))
                                    }
                                }
                                _ => { }
                            }
                            si += 1
                        }
                    } else if tok == gotoken.CONST or tok == gotoken.VAR then {
                        let mutable si = 0
                        while si < gd.Specs.length() {
                            when gd.Specs[si] is {
                                GoAstNode.node_valueSpec(value: vs) => {
                                    let names = godoc_ident_list(vs.Names)
                                    if all_decls or godoc_exported(names) then {
                                        let mutable doc = godoc_opt_doc_text(vs.Doc)
                                        if doc.length() == 0 then { doc = godoc_opt_doc_text(gd.Doc) }
                                        let value = GoDocValue(doc: doc, names: names, decl: Option.some(value: GoAstNode.node_genDecl(value: gd)))
                                        if tok == gotoken.CONST then {
                                            pkg.consts.push(value)
                                        } else {
                                            pkg.vars.push(value)
                                        }
                                    }
                                }
                                _ => { }
                            }
                            si += 1
                        }
                    }
                }
                _ => { }
            }
            d += 1
        }
        pkg.notes = godoc_scan_notes(file.Comments, pkg.notes)
        f += 1
    }
    pkg.bugs = godoc_bugs_from_notes(pkg.notes)
    pkg.examples = godoc_extract_examples(files, 0)
    return pkg
}

function godoc_nodes_to_files(nodes: [GoAstNode]) -> [GoAstFile] {
    let mutable files: [GoAstFile] = []
    let mutable i = 0
    while i < nodes.length() {
        when nodes[i] is {
            GoAstNode.node_file(value: f) => { files.push(f) }
            _ => { }
        }
        i += 1
    }
    return files
}

function godoc_new(pkg: GoPackage, import_path: string, mode: integer) -> GoDocPackage {
    let files = godoc_nodes_to_files(pkg.Files)
    return godoc_build_package(files, import_path, mode)
}

function godoc_new_from_files(fset: integer, files: [GoAstFile], import_path: string, mode: integer) -> Result<GoDocPackage, Error> {
    if files.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "go/doc: no files"))
    }
    return Result.ok(value: godoc_build_package(files, import_path, mode))
}

function godoc_illegal_prefixes() -> [string] {
    return ["copyright", "all rights", "author"]
}

function godoc_synopsis(text: string) -> string {
    let mutable ppp = '\u0000'
    let mutable pp = '\u0000'
    let mutable p = '\u0000'
    let mutable end = -1
    let mutable i = 0
    while i < text.length() and end < 0 {
        let mutable q = text[i]
        if q == '\n' or q == '\r' or q == '\t' then { q = ' ' }
        if q == ' ' and p == '.' and (not unicode.is_upper(pp) or unicode.is_upper(ppp)) then {
            end = i
        } else if p == '。' or p == '．' then {
            end = i
        }
        ppp = pp
        pp = p
        p = q
        i += 1
    }
    let mutable sentence = text
    if end >= 0 then { sentence = text[from 0 until end] }
    let lower = strings.to_lower(sentence)
    let prefixes = godoc_illegal_prefixes()
    let mutable k = 0
    while k < prefixes.length() {
        if strings.starts_with(lower, prefixes[k]) then { return "" }
        k += 1
    }
    let mutable out = new_string_builder()
    let mutable prev_space = true
    let mutable j = 0
    while j < sentence.length() {
        let ch = sentence[j]
        if ch == '\n' or ch == '\r' or ch == '\t' or ch == ' ' then {
            if not prev_space then { out.append_char(' ') }
            prev_space = true
        } else {
            out.append_char(ch)
            prev_space = false
        }
        j += 1
    }
    return strings.trim(out.to_string())
}

function godoc_is_predeclared(s: string) -> boolean {
    let types = ["any", "bool", "byte", "comparable", "complex64", "complex128", "error", "float32", "float64", "int", "int8", "int16", "int32", "int64", "rune", "string", "uint", "uint8", "uint16", "uint32", "uint64", "uintptr"]
    let funcs = ["append", "cap", "clear", "close", "complex", "copy", "delete", "imag", "len", "make", "max", "min", "new", "panic", "print", "println", "real", "recover"]
    let consts = ["false", "iota", "nil", "true"]
    if godoc_strings_contains(types, s) then { return true }
    if godoc_strings_contains(funcs, s) then { return true }
    return godoc_strings_contains(consts, s)
}

function godoc_to_html(text: string, words: [string]) -> string {
    return doccomment.print_html(doccomment.parse(text))
}

function godoc_to_text(text: string, prefix: string, code_prefix: string, width: integer) -> string {
    let doc = doccomment.parse(text)
    let mutable printer = doccomment.new_printer()
    printer.text_prefix = prefix
    printer.text_code_prefix = code_prefix
    printer.text_width = width
    return doccomment.print_text_with(doc, printer)
}

function godoc_package_synopsis(p: GoDocPackage, text: string) -> string {
    return godoc_synopsis(text)
}

function godoc_package_html(p: GoDocPackage, text: string) -> string {
    return doccomment.print_html(doccomment.parse(text))
}

function godoc_package_markdown(p: GoDocPackage, text: string) -> string {
    return doccomment.print_markdown(doccomment.parse(text))
}

function godoc_package_text(p: GoDocPackage, text: string) -> string {
    return doccomment.print_text(doccomment.parse(text))
}

function godoc_package_parser(p: GoDocPackage) -> DocParser {
    return doccomment.new_parser()
}

function godoc_package_printer(p: GoDocPackage) -> DocPrinter {
    return doccomment.new_printer()
}

function godoc_package_filter(p: GoDocPackage, f: function(string) -> boolean) -> GoDocPackage {
    let mutable out = p
    let mutable consts: [GoDocValue] = []
    let mutable i = 0
    while i < p.consts.length() {
        let mutable keep = false
        let mutable j = 0
        while j < p.consts[i].names.length() {
            if f(p.consts[i].names[j]) then { keep = true }
            j += 1
        }
        if keep then { consts.push(p.consts[i]) }
        i += 1
    }
    out.consts = consts
    let mutable vars: [GoDocValue] = []
    i = 0
    while i < p.vars.length() {
        let mutable keep = false
        let mutable j = 0
        while j < p.vars[i].names.length() {
            if f(p.vars[i].names[j]) then { keep = true }
            j += 1
        }
        if keep then { vars.push(p.vars[i]) }
        i += 1
    }
    out.vars = vars
    let mutable types: [GoDocType] = []
    i = 0
    while i < p.types.length() {
        if f(p.types[i].name) then { types.push(p.types[i]) }
        i += 1
    }
    out.types = types
    let mutable funcs: [GoDocFunc] = []
    i = 0
    while i < p.funcs.length() {
        if f(p.funcs[i].name) then { funcs.push(p.funcs[i]) }
        i += 1
    }
    out.funcs = funcs
    return out
}

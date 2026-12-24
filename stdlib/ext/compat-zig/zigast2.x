// X standard library: Zod AST construct extraction helpers (module zigast2)
//
// Token-driven helpers corresponding to std.zig.Ast construct methods: locate
// the first matching construct token, compute its balanced token span, and
// return tag/first-token/last-token/source-slice information. These helpers
// expose genuine lexical AST ranges without claiming full structural node
// layout parity with the Zig compiler's packed Ast.

module zigast2

import format
import strings
import zigast

record ZigAstConstruct {
    kind: string,
    tag: string,
    first_token: integer,
    last_token: integer,
    start: integer,
    end: integer,
    text: string,
}

record ZigAstSpanRange {
    start: integer,
    end: integer,
}

function zigast2_empty_construct(kind: string) -> ZigAstConstruct {
    return ZigAstConstruct(kind: kind, tag: "none", first_token: -1, last_token: -1, start: 0, end: 0, text: "")
}

function zigast2_match_open(tag: string) -> boolean {
    return tag == "l_brace" or tag == "l_paren" or tag == "l_bracket"
}

function zigast2_matching_close(open_tag: string) -> string {
    if open_tag == "l_brace" then { return "r_brace" }
    if open_tag == "l_paren" then { return "r_paren" }
    return "r_bracket"
}

function zigast2_scan_span(source: string, kind: string) -> ZigAstConstruct {
    let tokens = zigast.tokenize(source)
    if tokens.length() == 0 then { return zigast2_empty_construct(kind) }
    let mutable mut_want: [string] = []
    if kind == "if" or kind == "ifFull" or kind == "ifSimple" or kind == "fullIf" then {
        mut_want.push("keyword_if")
    } else if kind == "while" or kind == "whileFull" or kind == "whileSimple" or kind == "whileCont" or kind == "fullWhile" then {
        mut_want.push("keyword_while")
    } else if kind == "for" or kind == "forFull" or kind == "forSimple" or kind == "fullFor" then {
        mut_want.push("keyword_for")
    } else if kind == "switch" or kind == "switchFull" or kind == "switchCase" or kind == "switchCaseOne" or kind == "fullSwitch" or kind == "fullSwitchCase" then {
        mut_want.push("keyword_switch")
    } else if kind == "asm" or kind == "asmFull" or kind == "asmSimple" or kind == "fullAsm" then {
        mut_want.push("keyword_asm")
    } else if kind == "fnProto" or kind == "fnProtoOne" or kind == "fnProtoMulti" or kind == "fnProtoSimple" or kind == "fullFnProto" then {
        mut_want.push("keyword_fn")
    } else if kind == "containerDecl" or kind == "containerDeclArg" or kind == "containerDeclRoot" or kind == "containerDeclTwo" or kind == "fullContainerDecl" or kind == "taggedUnion" or kind == "taggedUnionEnumTag" or kind == "taggedUnionTwo" then {
        mut_want.push("keyword_struct")
        mut_want.push("keyword_enum")
        mut_want.push("keyword_union")
        mut_want.push("keyword_opaque")
    } else if kind == "containerField" or kind == "containerFieldAlign" or kind == "containerFieldInit" or kind == "fullContainerField" then {
        mut_want.push("identifier")
        mut_want.push("colon")
    } else if kind == "arrayInit" or kind == "arrayInitDot" or kind == "arrayInitDotTwo" or kind == "arrayInitOne" or kind == "arrayType" or kind == "arrayTypeSentinel" or kind == "fullArrayInit" or kind == "fullArrayType" or kind == "slice" or kind == "sliceOpen" or kind == "sliceSentinel" or kind == "fullSlice" then {
        mut_want.push("l_bracket")
    } else if kind == "callFull" or kind == "callOne" or kind == "fullCall" or kind == "structInit" or kind == "structInitDot" or kind == "structInitDotTwo" or kind == "structInitOne" or kind == "fullStructInit" then {
        mut_want.push("l_paren")
        mut_want.push("l_brace")
    } else if kind == "ptrType" or kind == "ptrTypeAligned" or kind == "ptrTypeBitRange" or kind == "ptrTypeSentinel" or kind == "fullPtrType" then {
        mut_want.push("asterisk")
        mut_want.push("question_mark")
    } else if kind == "globalVarDecl" or kind == "localVarDecl" or kind == "simpleVarDecl" or kind == "alignedVarDecl" or kind == "fullVarDecl" or kind == "assignDestructure" then {
        mut_want.push("keyword_const")
        mut_want.push("keyword_var")
    } else if kind == "blockStatements" then {
        mut_want.push("l_brace")
    } else if kind == "builtinCallParams" then {
        mut_want.push("builtin")
    } else {
        mut_want.push("identifier")
        mut_want.push("keyword_fn")
        mut_want.push("keyword_const")
        mut_want.push("keyword_var")
    }
    let mutable mut_idx = 0
    let mutable mut_found = false
    let mutable wi = 0
    while wi < mut_want.length() and not mut_found {
        let mutable ti = 0
        while ti < tokens.length() and not mut_found {
            if tokens[ti].tag == mut_want[wi] then {
                mut_idx = ti
                mut_found = true
            }
            ti = ti + 1
        }
        wi = wi + 1
    }
    if not mut_found then { return zigast2_empty_construct(kind) }
    let start_tok = tokens[mut_idx]
    let mutable mut_last = mut_idx
    let open_tag = start_tok.tag
    if zigast2_match_open(open_tag) then {
        let close_tag = zigast2_matching_close(open_tag)
        let mutable mut_depth = 0
        let mutable i = mut_idx
        while i < tokens.length() {
            if tokens[i].tag == open_tag then { mut_depth = mut_depth + 1 }
            else if tokens[i].tag == close_tag then {
                mut_depth = mut_depth - 1
                if mut_depth == 0 then {
                    mut_last = i
                    i = tokens.length()
                }
            }
            if i < tokens.length() then { i = i + 1 }
        }
    } else {
        let mutable i = mut_idx
        let mutable mut_done = false
        while i < tokens.length() and not mut_done {
            if tokens[i].tag == "semicolon" then {
                mut_last = i
                mut_done = true
            }
            i = i + 1
        }
        if not mut_done then { mut_last = tokens.length() - 1 }
    }
    let start_off = tokens[mut_idx].start
    let end_off = tokens[mut_last].end
    let text = source[from start_off until end_off]
    return ZigAstConstruct(kind: kind, tag: start_tok.tag, first_token: mut_idx, last_token: mut_last,
        start: start_off, end: end_off, text: text)
}

function zigast2_first_token(source: string) -> integer {
    let tokens = zigast.tokenize(source)
    if tokens.length() == 0 then { return -1 }
    return tokens[0].start
}
function zigast2_last_token(source: string) -> integer {
    let tokens = zigast.tokenize(source)
    if tokens.length() == 0 then { return -1 }
    return tokens[tokens.length() - 1].start
}
function zigast2_tokens_to_span(start: integer, end: integer) -> ZigAstSpanRange {
    return ZigAstSpanRange(start: start, end: end)
}
function zigast2_node_to_span(construct: ZigAstConstruct) -> ZigAstSpanRange {
    return ZigAstSpanRange(start: construct.start, end: construct.end)
}
function zigast2_node_tag(construct: ZigAstConstruct) -> string { return construct.tag }
function zigast2_node_main_token(construct: ZigAstConstruct) -> integer { return construct.first_token }
function zigast2_node_data(construct: ZigAstConstruct) -> string { return construct.text }
function zigast2_extra_data(source: string, index: integer) -> string {
    let tokens = zigast.tokenize(source)
    if index < 0 or index >= tokens.length() then { return "" }
    return source[from tokens[index].start until tokens[index].end]
}
function zigast2_extra_data_slice(source: string, start: integer, count: integer) -> [string] {
    let mutable mut_out: [string] = []
    let tokens = zigast.tokenize(source)
    let mutable i = start
    while i < start + count and i < tokens.length() {
        if i >= 0 then { mut_out.push(source[from tokens[i].start until tokens[i].end]) }
        i = i + 1
    }
    return mut_out
}
function zigast2_extra_data_slice_with_len(source: string, start: integer, len: integer) -> [string] {
    return zigast2_extra_data_slice(source, start, len)
}
function zigast2_is_token_preceded_by_tags(source: string, token_index: integer, tags: [string]) -> boolean {
    let tokens = zigast.tokenize(source)
    if token_index <= 0 or token_index >= tokens.length() then { return false }
    let prev = tokens[token_index - 1].tag
    let mutable i = 0
    while i < tags.length() {
        if prev == tags[i] then { return true }
        i = i + 1
    }
    return false
}
function zigast2_root_decls(source: string) -> [string] {
    let mutable mut_out: [string] = []
    let tokens = zigast.tokenize(source)
    let mutable mut_depth = 0
    let mutable i = 0
    while i < tokens.length() {
        let tag = tokens[i].tag
        if tag == "l_brace" then { mut_depth = mut_depth + 1 }
        else if tag == "r_brace" and mut_depth > 0 then { mut_depth = mut_depth - 1 }
        else if mut_depth == 0 and (tag == "keyword_pub" or tag == "keyword_fn" or tag == "keyword_const" or tag == "keyword_var" or tag == "keyword_test" or tag == "keyword_comptime") then {
            let c = zigast2_scan_span(source, "rootDecl")
            let start_idx = i
            let mutable end_idx = i
            if tag == "keyword_pub" and i + 1 < tokens.length() then { end_idx = i + 1 }
            let start_off = tokens[start_idx].start
            let end_off = tokens[end_idx].end
            if end_off > start_off and end_off <= source.length() then {
                mut_out.push(source[from start_off until end_off])
            }
        }
        i = i + 1
    }
    return mut_out
}
function zigast2_render_error(message: string) -> string {
    return "error: " + message
}
function zigast2_container_field_convert_to_non_tuple_like(field: string) -> string {
    return strings.trim(field)
}
function zigast2_fn_proto_iterate(source: string, start: integer) -> [ZigAstConstruct] {
    let tokens = zigast.tokenize(source)
    let mutable mut_out: [ZigAstConstruct] = []
    let mutable i = start
    while i < tokens.length() {
        if tokens[i].tag == "keyword_fn" then {
            let sub = source[from tokens[i].start until source.length()]
            let c = zigast2_scan_span(sub, "fnProto")
            mut_out.push(c)
        }
        i = i + 1
    }
    return mut_out
}
function zigast2_fn_proto_iterator_next(items: [ZigAstConstruct], index: integer) -> Option<ZigAstConstruct> {
    if index < 0 or index >= items.length() then { return Option.none }
    return Option.some(value: items[index])
}

function zigast2_ast_alignedvardecl(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "alignedVarDecl")
}

function zigast2_ast_arrayinit(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "arrayInit")
}

function zigast2_ast_arrayinitdot(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "arrayInitDot")
}

function zigast2_ast_arrayinitdottwo(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "arrayInitDotTwo")
}

function zigast2_ast_arrayinitone(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "arrayInitOne")
}

function zigast2_ast_arraytype(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "arrayType")
}

function zigast2_ast_arraytypesentinel(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "arrayTypeSentinel")
}

function zigast2_ast_asmfull(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "asmFull")
}

function zigast2_ast_asmsimple(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "asmSimple")
}

function zigast2_ast_assigndestructure(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "assignDestructure")
}

function zigast2_ast_blockstatements(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "blockStatements")
}

function zigast2_ast_builtincallparams(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "builtinCallParams")
}

function zigast2_ast_callfull(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "callFull")
}

function zigast2_ast_callone(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "callOne")
}

function zigast2_ast_containerdecl(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "containerDecl")
}

function zigast2_ast_containerdeclarg(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "containerDeclArg")
}

function zigast2_ast_containerdeclroot(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "containerDeclRoot")
}

function zigast2_ast_containerdecltwo(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "containerDeclTwo")
}

function zigast2_ast_containerfield(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "containerField")
}

function zigast2_ast_containerfieldalign(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "containerFieldAlign")
}

function zigast2_ast_containerfieldinit(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "containerFieldInit")
}

function zigast2_ast_fnproto(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fnProto")
}

function zigast2_ast_fnprotomulti(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fnProtoMulti")
}

function zigast2_ast_fnprotoone(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fnProtoOne")
}

function zigast2_ast_fnprotosimple(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fnProtoSimple")
}

function zigast2_ast_forfull(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "forFull")
}

function zigast2_ast_forsimple(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "forSimple")
}

function zigast2_ast_fullarrayinit(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fullArrayInit")
}

function zigast2_ast_fullarraytype(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fullArrayType")
}

function zigast2_ast_fullasm(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fullAsm")
}

function zigast2_ast_fullcall(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fullCall")
}

function zigast2_ast_fullcontainerdecl(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fullContainerDecl")
}

function zigast2_ast_fullcontainerfield(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fullContainerField")
}

function zigast2_ast_fullfnproto(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fullFnProto")
}

function zigast2_ast_fullfor(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fullFor")
}

function zigast2_ast_fullif(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fullIf")
}

function zigast2_ast_fullptrtype(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fullPtrType")
}

function zigast2_ast_fullslice(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fullSlice")
}

function zigast2_ast_fullstructinit(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fullStructInit")
}

function zigast2_ast_fullswitch(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fullSwitch")
}

function zigast2_ast_fullswitchcase(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fullSwitchCase")
}

function zigast2_ast_fullvardecl(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fullVarDecl")
}

function zigast2_ast_fullwhile(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "fullWhile")
}

function zigast2_ast_globalvardecl(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "globalVarDecl")
}

function zigast2_ast_iffull(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "ifFull")
}

function zigast2_ast_ifsimple(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "ifSimple")
}

function zigast2_ast_localvardecl(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "localVarDecl")
}

function zigast2_ast_ptrtype(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "ptrType")
}

function zigast2_ast_ptrtypealigned(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "ptrTypeAligned")
}

function zigast2_ast_ptrtypebitrange(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "ptrTypeBitRange")
}

function zigast2_ast_ptrtypesentinel(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "ptrTypeSentinel")
}

function zigast2_ast_simplevardecl(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "simpleVarDecl")
}

function zigast2_ast_slice(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "slice")
}

function zigast2_ast_sliceopen(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "sliceOpen")
}

function zigast2_ast_slicesentinel(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "sliceSentinel")
}

function zigast2_ast_structinit(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "structInit")
}

function zigast2_ast_structinitdot(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "structInitDot")
}

function zigast2_ast_structinitdottwo(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "structInitDotTwo")
}

function zigast2_ast_structinitone(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "structInitOne")
}

function zigast2_ast_switchcase(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "switchCase")
}

function zigast2_ast_switchcaseone(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "switchCaseOne")
}

function zigast2_ast_switchfull(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "switchFull")
}

function zigast2_ast_taggedunion(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "taggedUnion")
}

function zigast2_ast_taggedunionenumtag(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "taggedUnionEnumTag")
}

function zigast2_ast_taggeduniontwo(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "taggedUnionTwo")
}

function zigast2_ast_whilecont(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "whileCont")
}

function zigast2_ast_whilefull(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "whileFull")
}

function zigast2_ast_whilesimple(source: string) -> ZigAstConstruct {
    return zigast2_scan_span(source, "whileSimple")
}

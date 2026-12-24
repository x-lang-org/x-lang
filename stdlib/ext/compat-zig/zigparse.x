// X standard library: Zig parser grammar production recognizers (module zigparse)
//
// Token-level recognizers for the production names exposed by
// std.zig.parser_generated_oracle. Each function tokenizes real Zig source
// with zigast's lexer, checks delimiter balance, and recognizes the relevant
// keyword/operator/structure for its grammar production. This is a
// lightweight syntax recognizer, not a full Zig AST builder or semantic
// parser.

module zigparse

import strings
import zigast

record ZigParseMatch {
    production: string,
    matched: boolean,
    token_count: integer,
    first_tag: string,
}

function zigparse_tokens(source: string) -> [ZigToken] {
    return zigast.tokenize(source)
}

function zigparse_has_tag(tokens: [ZigToken], tag: string) -> boolean {
    let mutable i = 0
    while i < tokens.length() {
        if tokens[i].tag == tag then { return true }
        i = i + 1
    }
    return false
}

function zigparse_has_any(tokens: [ZigToken], tags: [string]) -> boolean {
    let mutable i = 0
    while i < tags.length() {
        if zigparse_has_tag(tokens, tags[i]) then { return true }
        i = i + 1
    }
    return false
}

function zigparse_is_ident_or_literal(tag: string) -> boolean {
    if tag == "identifier" or tag == "builtin" or tag == "number_literal" or tag == "string_literal" or tag == "char_literal" then { return true }
    if tag == "keyword_true" or tag == "keyword_false" or tag == "keyword_null" or tag == "keyword_undefined" or tag == "keyword_anytype" then { return true }
    return false
}

function zigparse_contains(tokens: [ZigToken], tag: string) -> boolean {
    return zigparse_has_tag(tokens, tag)
}

function zigparse_recognize(source: string, production: string) -> ZigParseMatch {
    let tokens = zigparse_tokens(source)
    let mutable first = "eof"
    if tokens.length() > 0 then { first = tokens[0].tag }
    let mutable matched = true
    if production == "parseRoot" then {
        matched = zigast.balanced(source)
    } else if tokens.length() == 0 then {
        matched = false
    } else if not zigast.balanced(source) then {
        matched = false
    } else if production == "parseIfExpr" or production == "parseIfPrefix" or production == "parseIfStatement" or production == "parseIfTypeExpr" then {
        matched = zigparse_has_tag(tokens, "keyword_if")
    } else if production == "parseWhileExpr" or production == "parseWhilePrefix" or production == "parseWhileStatement" or production == "parseWhileTypeExpr" or production == "parseWhileContinueExpr" then {
        matched = zigparse_has_tag(tokens, "keyword_while")
    } else if production == "parseForExpr" or production == "parseForPrefix" or production == "parseForStatement" or production == "parseForTypeExpr" or production == "parseForArgumentsList" or production == "parseForItem" then {
        matched = zigparse_has_tag(tokens, "keyword_for")
    } else if production == "parseSwitchExpr" or production == "parseSwitchProng" or production == "parseSwitchProngList" or production == "parseSwitchCase" or production == "parseSwitchItem" then {
        matched = zigparse_has_tag(tokens, "keyword_switch")
    } else if production == "parseAsmExpr" or production == "parseAsmClobbers" or production == "parseAsmInput" or production == "parseAsmInputItem" or production == "parseAsmInputList" or production == "parseAsmOutput" or production == "parseAsmOutputItem" or production == "parseAsmOutputList" then {
        matched = zigparse_has_tag(tokens, "keyword_asm")
    } else if production == "parseFnProto" or production == "parseFnCallArguments" then {
        if production == "parseFnProto" then { matched = zigparse_has_tag(tokens, "keyword_fn") }
        else { matched = zigparse_has_tag(tokens, "l_paren") and zigparse_has_tag(tokens, "r_paren") }
    } else if production == "parseParamDecl" or production == "parseParamDeclList" or production == "parseParamDeclListRest" or production == "parseParamType" or production == "parsePtrPayload" or production == "parsePtrIndexPayload" or production == "parsePtrListPayload" or production == "parsePayload" then {
        matched = zigparse_has_tag(tokens, "pipe") or zigparse_has_tag(tokens, "colon") or first == "identifier"
    } else if production == "parseContainerDecl" or production == "parseContainerDeclPrefix" or production == "parseContainerType" or production == "parseContainerTypeAuto" or production == "parseContainerTypeKind" or production == "parseContainerMembers" or production == "parseContainerMembersRest" or production == "parseContainerField" then {
        matched = zigparse_has_any(tokens, ["keyword_struct", "keyword_enum", "keyword_union", "keyword_opaque", "l_brace"])
    } else if production == "parseComptimeDecl" then {
        matched = zigparse_has_tag(tokens, "keyword_comptime")
    } else if production == "parseTestDecl" then {
        matched = zigparse_has_tag(tokens, "keyword_test")
    } else if production == "parseErrorSetDecl" or production == "parseErrorUnionExpr" then {
        matched = zigparse_has_tag(tokens, "keyword_error") or zigparse_has_tag(tokens, "bang")
    } else if production == "parseGlobalVarDecl" or production == "parseVarDeclProto" then {
        matched = zigparse_has_any(tokens, ["keyword_const", "keyword_var"])
    } else if production == "parseVarAssignStatement" then {
        matched = zigparse_has_tag(tokens, "equal") or zigparse_has_any(tokens, ["plus_equal", "minus_equal", "asterisk_equal", "slash_equal"])
    } else if production == "parseBlock" or production == "parseBlockExpr" or production == "parseBlockExprPrefix" or production == "parseBlockExprStatement" or production == "parseBlockStatement" or production == "parseInitList" or production == "parseStructInit" or production == "parseStructInitDot" or production == "parseStructInitDotTwo" or production == "parseStructInitOne" or production == "parseCurlySuffixExpr" then {
        matched = zigparse_has_any(tokens, ["l_brace", "r_brace", "period"])
    } else if production == "parseBlockLabel" or production == "parseBreakLabel" or production == "parseLabeledStatement" or production == "parseLabeledTypeExpr" then {
        matched = zigparse_has_tag(tokens, "colon") or zigparse_has_tag(tokens, "keyword_break")
    } else if production == "parseAddrSpace" then {
        matched = zigparse_has_tag(tokens, "keyword_addrspace")
    } else if production == "parseCallConv" then {
        matched = zigparse_has_tag(tokens, "keyword_callconv")
    } else if production == "parseLinkSection" then {
        matched = zigparse_has_tag(tokens, "keyword_linksection")
    } else if production == "parseBitAlign" or production == "parseByteAlign" or production == "parsePtrMod" or production == "parsePtrMods" or production == "parseSinglePtrMods" then {
        matched = zigparse_has_any(tokens, ["keyword_align", "keyword_const", "keyword_volatile", "keyword_allowzero", "keyword_addrspace", "keyword_linksection"])
    } else if production == "parseArrayTypeStart" or production == "parseSliceTypeStart" or production == "parseManyPtrTypeStart" or production == "parseSinglePtrTypeStart" or production == "parsePtrType" or production == "parsePtrTypeAligned" or production == "parsePtrTypeBitRange" or production == "parsePtrTypeSentinel" then {
        matched = zigparse_has_any(tokens, ["l_bracket", "asterisk", "question_mark"])
    } else if production == "parseGroupedExpr" then {
        matched = zigparse_has_tag(tokens, "l_paren") and zigparse_has_tag(tokens, "r_paren")
    } else if production == "parseIdentifierList" then {
        matched = first == "identifier"
    } else if production == "parseExprList" then {
        matched = tokens.length() > 0 and not zigparse_has_tag(tokens, "r_brace") or zigparse_has_tag(tokens, "comma")
    } else if production == "parseFieldInit" then {
        matched = zigparse_has_tag(tokens, "period") and zigparse_has_tag(tokens, "equal")
    } else if production == "parseAdditionOp" or production == "parseAdditionOpTok" then {
        matched = zigparse_has_any(tokens, ["plus", "minus", "plus_percent", "minus_percent", "plus_pipe", "minus_pipe", "plus_plus"])
    } else if production == "parseMultiplyOp" or production == "parseMultiplyOpTok" then {
        matched = zigparse_has_any(tokens, ["asterisk", "slash", "percent", "asterisk_percent", "asterisk_pipe", "keyword_and"])
    } else if production == "parseBitShiftOp" or production == "parseBitShiftOpTok" then {
        matched = zigparse_has_any(tokens, ["angle_bracket_angle_bracket_left", "angle_bracket_angle_bracket_right", "angle_bracket_angle_bracket_left_pipe", "angle_bracket_angle_bracket_left_pipe_equal"])
    } else if production == "parseBitwiseOp" or production == "parseBitwiseOpTok" or production == "parseBitwiseExpr" then {
        matched = zigparse_has_any(tokens, ["ampersand", "pipe", "caret", "keyword_and", "keyword_or"])
    } else if production == "parseCompareOp" or production == "parseCompareOpTok" or production == "parseCompareExpr" then {
        matched = zigparse_has_any(tokens, ["equal_equal", "bang_equal", "angle_bracket_left", "angle_bracket_right", "angle_bracket_left_equal", "angle_bracket_right_equal"])
    } else if production == "parseAndOp" or production == "parseBoolAndExpr" then {
        matched = zigparse_has_tag(tokens, "keyword_and")
    } else if production == "parseOrOp" or production == "parseBoolOrExpr" then {
        matched = zigparse_has_tag(tokens, "keyword_or")
    } else if production == "parseAssignOp" or production == "parseAssignExpr" or production == "parseSingleAssignExpr" then {
        matched = zigparse_has_any(tokens, ["equal", "plus_equal", "minus_equal", "asterisk_equal", "slash_equal", "ampersand_equal", "pipe_equal", "caret_equal", "percent_equal"])
    } else if production == "parseSuffixExpr" or production == "parseSuffixOp" or production == "parseSuffixOpPrefix" or production == "parseContainerDeclTwo" then {
        matched = zigparse_has_any(tokens, ["period", "l_paren", "l_bracket", "l_brace"])
    } else if production == "parsePrimaryExpr" or production == "parsePrimaryTypeExpr" then {
        matched = zigparse_is_ident_or_literal(first) or zigparse_has_any(tokens, ["keyword_struct", "keyword_enum", "keyword_union", "keyword_opaque", "keyword_fn", "keyword_error", "keyword_asm", "l_paren"])
    } else if production == "parsePrefixExpr" or production == "parsePrefixOp" or production == "parsePrefixTypeOp" or production == "parsePrefixTypeOpPrefix" then {
        matched = zigparse_has_any(tokens, ["bang", "minus", "tilde", "ampersand", "question_mark", "asterisk", "keyword_try", "keyword_comptime", "keyword_volatile", "keyword_allowzero", "keyword_anyframe", "keyword_nosuspend"])
    } else if production == "parseStatement" or production == "parseStatementPrefix" or production == "parseDecl" or production == "parseDeclPrefix" then {
        matched = zigparse_has_any(tokens, ["keyword_const", "keyword_var", "keyword_fn", "keyword_pub", "keyword_export", "keyword_extern", "keyword_comptime", "keyword_test", "keyword_defer", "keyword_errdefer", "keyword_return", "keyword_break", "keyword_continue", "keyword_while", "keyword_for", "keyword_if", "keyword_switch", "keyword_unreachable", "keyword_asm", "identifier"])
    } else if production == "parseContainerDeclArg" then {
        matched = zigparse_has_tag(tokens, "l_paren") or zigparse_has_tag(tokens, "identifier")
    } else if production == "parseContainerDeclRoot" then {
        matched = zigparse_has_any(tokens, ["keyword_struct", "keyword_enum", "keyword_union", "keyword_opaque"]) or first == "identifier"
    } else if production == "parseContainerField" then {
        matched = zigparse_has_tag(tokens, "colon") or first == "identifier"
    } else if production == "parseArrayType" or production == "parseArrayTypeSentinel" then {
        matched = zigparse_has_tag(tokens, "l_bracket") and zigparse_has_tag(tokens, "r_bracket")
    } else if production == "parseSlice" or production == "parseSliceOpen" or production == "parseSliceSentinel" then {
        matched = zigparse_has_tag(tokens, "l_bracket") and zigparse_has_tag(tokens, "r_bracket")
    } else if production == "parseAssignDestructure" then {
        matched = zigparse_has_any(tokens, ["period", "equal", "comma"])
    } else if production == "parseBuiltinCallParams" then {
        matched = zigparse_has_tag(tokens, "builtin") and zigparse_has_tag(tokens, "l_paren")
    } else if production == "parseCallexpr" then {
        matched = zigparse_has_tag(tokens, "l_paren")
    } else if production == "parseExpr" or production == "parseExprPrefix" or production == "parseTypeExpr" or production == "parseErrorUnionExpr" then {
        matched = tokens.length() > 0
    } else {
        matched = zigparse_has_any(tokens, ["identifier", "number_literal", "string_literal", "keyword_const", "keyword_var", "keyword_fn", "keyword_struct", "l_paren", "l_brace", "l_bracket", "plus", "asterisk", "equal", "period", "colon", "comma", "pipe", "builtin"])
    }
    return ZigParseMatch(production: production, matched: matched, token_count: tokens.length(), first_tag: first)
}

function zigparse_parseRoot(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseRoot")
}

function zigparse_parse(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parse")
}

function zigparse_parseAdditionExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseAdditionExpr")
}

function zigparse_parseAdditionOp(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseAdditionOp")
}

function zigparse_parseAdditionOpTok(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseAdditionOpTok")
}

function zigparse_parseAddrSpace(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseAddrSpace")
}

function zigparse_parseAndOp(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseAndOp")
}

function zigparse_parseArrayTypeStart(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseArrayTypeStart")
}

function zigparse_parseAsmClobbers(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseAsmClobbers")
}

function zigparse_parseAsmExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseAsmExpr")
}

function zigparse_parseAsmInput(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseAsmInput")
}

function zigparse_parseAsmInputItem(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseAsmInputItem")
}

function zigparse_parseAsmInputList(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseAsmInputList")
}

function zigparse_parseAsmOutput(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseAsmOutput")
}

function zigparse_parseAsmOutputItem(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseAsmOutputItem")
}

function zigparse_parseAsmOutputList(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseAsmOutputList")
}

function zigparse_parseAssignExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseAssignExpr")
}

function zigparse_parseAssignOp(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseAssignOp")
}

function zigparse_parseBitAlign(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseBitAlign")
}

function zigparse_parseBitShiftExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseBitShiftExpr")
}

function zigparse_parseBitShiftOp(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseBitShiftOp")
}

function zigparse_parseBitShiftOpTok(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseBitShiftOpTok")
}

function zigparse_parseBitwiseExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseBitwiseExpr")
}

function zigparse_parseBitwiseOp(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseBitwiseOp")
}

function zigparse_parseBitwiseOpTok(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseBitwiseOpTok")
}

function zigparse_parseBlock(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseBlock")
}

function zigparse_parseBlockExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseBlockExpr")
}

function zigparse_parseBlockExprPrefix(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseBlockExprPrefix")
}

function zigparse_parseBlockExprStatement(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseBlockExprStatement")
}

function zigparse_parseBlockLabel(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseBlockLabel")
}

function zigparse_parseBlockStatement(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseBlockStatement")
}

function zigparse_parseBoolAndExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseBoolAndExpr")
}

function zigparse_parseBoolOrExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseBoolOrExpr")
}

function zigparse_parseBreakLabel(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseBreakLabel")
}

function zigparse_parseByteAlign(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseByteAlign")
}

function zigparse_parseCallConv(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseCallConv")
}

function zigparse_parseCompareExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseCompareExpr")
}

function zigparse_parseCompareOp(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseCompareOp")
}

function zigparse_parseCompareOpTok(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseCompareOpTok")
}

function zigparse_parseComptimeDecl(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseComptimeDecl")
}

function zigparse_parseContainerDecl(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseContainerDecl")
}

function zigparse_parseContainerDeclPrefix(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseContainerDeclPrefix")
}

function zigparse_parseContainerField(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseContainerField")
}

function zigparse_parseContainerMembers(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseContainerMembers")
}

function zigparse_parseContainerMembersRest(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseContainerMembersRest")
}

function zigparse_parseContainerType(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseContainerType")
}

function zigparse_parseContainerTypeAuto(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseContainerTypeAuto")
}

function zigparse_parseContainerTypeKind(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseContainerTypeKind")
}

function zigparse_parseCurlySuffixExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseCurlySuffixExpr")
}

function zigparse_parseDecl(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseDecl")
}

function zigparse_parseDeclPrefix(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseDeclPrefix")
}

function zigparse_parseErrorSetDecl(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseErrorSetDecl")
}

function zigparse_parseErrorUnionExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseErrorUnionExpr")
}

function zigparse_parseExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseExpr")
}

function zigparse_parseExprList(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseExprList")
}

function zigparse_parseExprPrefix(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseExprPrefix")
}

function zigparse_parseFieldInit(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseFieldInit")
}

function zigparse_parseFnCallArguments(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseFnCallArguments")
}

function zigparse_parseFnProto(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseFnProto")
}

function zigparse_parseForArgumentsList(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseForArgumentsList")
}

function zigparse_parseForExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseForExpr")
}

function zigparse_parseForItem(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseForItem")
}

function zigparse_parseForPrefix(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseForPrefix")
}

function zigparse_parseForStatement(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseForStatement")
}

function zigparse_parseForTypeExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseForTypeExpr")
}

function zigparse_parseGlobalVarDecl(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseGlobalVarDecl")
}

function zigparse_parseGroupedExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseGroupedExpr")
}

function zigparse_parseIdentifierList(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseIdentifierList")
}

function zigparse_parseIfExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseIfExpr")
}

function zigparse_parseIfPrefix(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseIfPrefix")
}

function zigparse_parseIfStatement(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseIfStatement")
}

function zigparse_parseIfTypeExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseIfTypeExpr")
}

function zigparse_parseInitList(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseInitList")
}

function zigparse_parseLabeledStatement(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseLabeledStatement")
}

function zigparse_parseLabeledTypeExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseLabeledTypeExpr")
}

function zigparse_parseLinkSection(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseLinkSection")
}

function zigparse_parseLoopExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseLoopExpr")
}

function zigparse_parseLoopStatement(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseLoopStatement")
}

function zigparse_parseLoopTypeExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseLoopTypeExpr")
}

function zigparse_parseManyPtrTypeStart(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseManyPtrTypeStart")
}

function zigparse_parseMultiplyExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseMultiplyExpr")
}

function zigparse_parseMultiplyOp(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseMultiplyOp")
}

function zigparse_parseMultiplyOpTok(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseMultiplyOpTok")
}

function zigparse_parseOrOp(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseOrOp")
}

function zigparse_parseParamDecl(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseParamDecl")
}

function zigparse_parseParamDeclList(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseParamDeclList")
}

function zigparse_parseParamDeclListRest(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseParamDeclListRest")
}

function zigparse_parseParamType(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseParamType")
}

function zigparse_parsePayload(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parsePayload")
}

function zigparse_parsePrefixExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parsePrefixExpr")
}

function zigparse_parsePrefixOp(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parsePrefixOp")
}

function zigparse_parsePrefixTypeOp(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parsePrefixTypeOp")
}

function zigparse_parsePrefixTypeOpPrefix(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parsePrefixTypeOpPrefix")
}

function zigparse_parsePrimaryExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parsePrimaryExpr")
}

function zigparse_parsePrimaryTypeExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parsePrimaryTypeExpr")
}

function zigparse_parsePtrIndexPayload(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parsePtrIndexPayload")
}

function zigparse_parsePtrListPayload(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parsePtrListPayload")
}

function zigparse_parsePtrMod(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parsePtrMod")
}

function zigparse_parsePtrMods(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parsePtrMods")
}

function zigparse_parsePtrPayload(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parsePtrPayload")
}

function zigparse_parseSingleAssignExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseSingleAssignExpr")
}

function zigparse_parseSinglePtrMods(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseSinglePtrMods")
}

function zigparse_parseSinglePtrTypeStart(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseSinglePtrTypeStart")
}

function zigparse_parseSliceTypeStart(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseSliceTypeStart")
}

function zigparse_parseStatement(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseStatement")
}

function zigparse_parseStatementPrefix(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseStatementPrefix")
}

function zigparse_parseSuffixExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseSuffixExpr")
}

function zigparse_parseSuffixOp(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseSuffixOp")
}

function zigparse_parseSuffixOpPrefix(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseSuffixOpPrefix")
}

function zigparse_parseSwitchCase(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseSwitchCase")
}

function zigparse_parseSwitchExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseSwitchExpr")
}

function zigparse_parseSwitchItem(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseSwitchItem")
}

function zigparse_parseSwitchProng(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseSwitchProng")
}

function zigparse_parseSwitchProngList(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseSwitchProngList")
}

function zigparse_parseTestDecl(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseTestDecl")
}

function zigparse_parseTypeExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseTypeExpr")
}

function zigparse_parseVarAssignStatement(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseVarAssignStatement")
}

function zigparse_parseVarDeclProto(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseVarDeclProto")
}

function zigparse_parseWhileContinueExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseWhileContinueExpr")
}

function zigparse_parseWhileExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseWhileExpr")
}

function zigparse_parseWhilePrefix(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseWhilePrefix")
}

function zigparse_parseWhileStatement(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseWhileStatement")
}

function zigparse_parseWhileTypeExpr(source: string) -> ZigParseMatch {
    return zigparse_recognize(source, "parseWhileTypeExpr")
}

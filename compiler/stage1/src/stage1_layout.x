// X stage1 self-hosting compiler: layout pass (module stage1_layout)
//
// A from-scratch X port of `can_end_statement` and `layout` in
// compiler/lib/lexer.ml.  It consumes the raw token stream produced by
// stage1_lexer (Newline tokens retained, `;` still an operator) and yields the
// parser-facing stream:
//
//   - Newline tokens are dropped.  At paren/bracket depth 0 a line break
//     becomes a StatementSeparator when the previous significant token can
//     end a statement; inside `(...)` / `[...]` line breaks are ignored.
//   - `{` saves the current paren depth and resets it to 0 so brace blocks
//     (including function bodies passed as call arguments) get their own
//     statement layout; `}` restores the saved depth.
//   - `;` becomes a StatementSeparator regardless of depth.
//   - A `}` followed (after any line breaks) by `else`, `catch`, or `finally`
//     continues the statement, so the line break does not produce a separator.
//   - Consecutive separators are deduplicated: emit_sep only fires when the
//     last emitted token was not a separator.
//   - Eof is emitted unchanged.
//   - Every emitted token keeps its original line/column/offset position; a
//     synthesized separator takes the position of the newline or `;` token
//     that caused it.
//
// Usage:
//   import stage1_layout
//   let laid_out = stage1_layout.apply_layout(tokens)
// (or call stage1_layout_apply_layout(tokens) directly).

module stage1_layout

import errors
import stage1_token

// True when token is an operator with exactly the given text.
function stage1_layout_token_is_operator(token: Stage1Token, text: string) -> boolean {
    when token.kind is {
        Stage1TokenKind.operator(text: operator_text) => { return operator_text == text }
        _ => { return false }
    }
    return false
}

// True when token is a keyword with exactly the given name.
function stage1_layout_token_is_keyword(token: Stage1Token, name: string) -> boolean {
    when token.kind is {
        Stage1TokenKind.keyword(name: keyword_name) => { return keyword_name == name }
        _ => { return false }
    }
    return false
}

function stage1_layout_token_is_newline(token: Stage1Token) -> boolean {
    when token.kind is {
        Stage1TokenKind.newline => { return true }
        _ => { return false }
    }
    return false
}

function stage1_layout_token_is_statement_separator(token: Stage1Token) -> boolean {
    when token.kind is {
        Stage1TokenKind.statement_separator => { return true }
        _ => { return false }
    }
    return false
}

function stage1_layout_token_is_eof(token: Stage1Token) -> boolean {
    when token.kind is {
        Stage1TokenKind.eof => { return true }
        _ => { return false }
    }
    return false
}

// Port of compiler/lib/lexer.ml `can_end_statement`:
//   Ident _ | Int _ | Float _ | Char _ | Str _ | Raw _ | Underscore -> true
//   Kw k -> k in [true; false; none; self; return; break; continue; any]
//           || prev_prev_prev_keyword_after_dot
//   Op ")" | Op "]" | Op "}" -> true
//   _ -> false
// `after_dot` is true when the significant token before `token` is Op ".".
function stage1_layout_can_end_statement(token: Stage1Token, after_dot: boolean) -> boolean {
    when token.kind is {
        Stage1TokenKind.identifier(name: _) => { return true }
        Stage1TokenKind.integer_literal(value: _) => { return true }
        Stage1TokenKind.float_literal(value: _) => { return true }
        Stage1TokenKind.character_literal(value: _) => { return true }
        Stage1TokenKind.string_literal(fragments: _) => { return true }
        Stage1TokenKind.raw_string_literal(value: _) => { return true }
        Stage1TokenKind.underscore => { return true }
        Stage1TokenKind.keyword(name: keyword_name) => {
            if after_dot then {
                return true
            }
            if keyword_name == "true" then { return true }
            if keyword_name == "false" then { return true }
            if keyword_name == "none" then { return true }
            if keyword_name == "self" then { return true }
            if keyword_name == "return" then { return true }
            if keyword_name == "break" then { return true }
            if keyword_name == "continue" then { return true }
            if keyword_name == "any" then { return true }
            return false
        }
        Stage1TokenKind.operator(text: operator_text) => {
            return operator_text == ")" or operator_text == "]" or operator_text == "}}"
        }
        Stage1TokenKind.newline => { return false }
        Stage1TokenKind.statement_separator => { return false }
        Stage1TokenKind.eof => { return false }
    }
    return false
}

function stage1_layout_make_separator(at: Stage1Token) -> Stage1Token {
    return Stage1Token(kind: Stage1TokenKind.statement_separator, line: at.line, column: at.column, offset: at.offset)
}

// Mutable pass state; records are reference values so `mutable` parameters
// propagate field updates and list mutations back to the caller.
record Stage1LayoutState {
    out: [Stage1Token],
    paren_depth: integer,
    brace_stack: [integer],
    prev_sig: Option<Stage1Token>,
    prev2_sig: Option<Stage1Token>,
    last_emitted_was_sep: boolean,
}

// Port of compiler/lib/lexer.ml `emit`: pushes a token and updates the
// separator flag (Sep keeps it true, Eof leaves it untouched, anything else
// clears it).
function stage1_layout_emit(mutable st: Stage1LayoutState, token: Stage1Token) {
    st.out.push(token)
    if stage1_layout_token_is_statement_separator(token) then {
        st.last_emitted_was_sep = true
    } else if stage1_layout_token_is_eof(token) then {
        // Eof neither marks nor clears the separator state.
    } else {
        st.last_emitted_was_sep = false
    }
}

function stage1_layout_emit_sep(mutable st: Stage1LayoutState, at: Stage1Token) {
    if not st.last_emitted_was_sep then {
        stage1_layout_emit(st, stage1_layout_make_separator(at))
    }
}

function stage1_layout_append_significant(mutable st: Stage1LayoutState, token: Stage1Token) {
    stage1_layout_emit(st, token)
    st.prev2_sig = st.prev_sig
    st.prev_sig = Option.some(value: token)
}

// Port of compiler/lib/lexer.ml `layout`.  Input: raw tokens from
// stage1_lexer.tokenize (ending in Eof).  Output: tokens with Newline removed,
// statement boundaries as StatementSeparator, and `;` rewritten.
function stage1_layout_apply_layout(tokens: [Stage1Token]) -> [Stage1Token] {
    let total = tokens.length()
    let mutable st = Stage1LayoutState(
        out: [],
        paren_depth: 0,
        brace_stack: [],
        prev_sig: Option.none,
        prev2_sig: Option.none,
        last_emitted_was_sep: false)
    let mutable i = 0
    while i < total {
        let t = tokens[i]
        if stage1_layout_token_is_newline(t) then {
            if st.paren_depth == 0 then {
                when st.prev_sig is {
                    Option.some(value: previous) => {
                        let mutable after_dot = false
                        when st.prev2_sig is {
                            Option.some(value: before_previous) => {
                                if stage1_layout_token_is_operator(before_previous, ".") then {
                                    after_dot = true
                                }
                            }
                            Option.none => { }
                        }
                        if stage1_layout_can_end_statement(previous, after_dot) then {
                            // Look ahead past line breaks for the `}` + else/catch/finally exception.
                            let mutable j = i + 1
                            while j < total and stage1_layout_token_is_newline(tokens[j]) {
                                j += 1
                            }
                            let mutable continuation = false
                            if stage1_layout_token_is_operator(previous, "}}") then {
                                if j < total then {
                                    let next = tokens[j]
                                    if stage1_layout_token_is_keyword(next, "else") or stage1_layout_token_is_keyword(next, "catch") or stage1_layout_token_is_keyword(next, "finally") then {
                                        continuation = true
                                    }
                                }
                            }
                            if not continuation then {
                                stage1_layout_emit_sep(st, t)
                            }
                        }
                    }
                    Option.none => { }
                }
            }
        } else if stage1_layout_token_is_operator(t, ";") then {
            stage1_layout_emit_sep(st, t)
        } else if stage1_layout_token_is_operator(t, "(") or stage1_layout_token_is_operator(t, "[") then {
            st.paren_depth += 1
            stage1_layout_append_significant(st, t)
        } else if stage1_layout_token_is_operator(t, ")") or stage1_layout_token_is_operator(t, "]") then {
            if st.paren_depth > 0 then {
                st.paren_depth -= 1
            }
            stage1_layout_append_significant(st, t)
        } else if stage1_layout_token_is_operator(t, "{{") then {
            st.brace_stack.push(st.paren_depth)
            st.paren_depth = 0
            stage1_layout_append_significant(st, t)
        } else if stage1_layout_token_is_operator(t, "}}") then {
            if st.brace_stack.length() > 0 then {
                let restored = st.brace_stack[st.brace_stack.length() - 1]
                st.brace_stack.pop()
                st.paren_depth = restored
            }
            stage1_layout_append_significant(st, t)
        } else if stage1_layout_token_is_eof(t) then {
            stage1_layout_emit(st, t)
        } else {
            stage1_layout_append_significant(st, t)
        }
        i += 1
    }
    return st.out
}

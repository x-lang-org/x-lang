// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/refactor/delete.go
module refactor

import fmt
import go.ast
import go.token
import go.types
import slices
import "golang.org/x/tools/go/ast/edge"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/typesinternal/typeindex"

// delete_var returns edits to delete the declaration of a variable or
// constant whose defining identifier is curId.
// It handles variants including:
// - GenDecl > ValueSpec versus AssignStmt;
// - RHS expression has effects, or not;
// - entire statement/declaration may be eliminated;
// and removes associated comments.
// If it cannot make the necessary edits, such as for a function
// parameter or result, it returns nil.
export function delete_var(tok_file: &token::File, info: &types::Info, cur_id: inspector::Cursor) -> [Edit] {
    when cur_id.parent_edge_kind() is {
        edge::VALUE_SPEC_NAMES => {
            return delete_var_from_value_spec(tok_file, info, cur_id)
        }
        edge::ASSIGN_STMT_LHS => {
            return delete_var_from_assign_stmt(tok_file, info, cur_id)
        }
    }
    return nil
}

// delete_var_from_value_spec returns edits to delete the declaration of a
// variable or constant within a ValueSpec.
// Precondition: curId is Ident beneath ValueSpec.Names beneath GenDecl.
// See also `delete_var_from_assign_stmt`, which has parallel structure.
function delete_var_from_value_spec(tok_file: &token::File, info: &types::Info, cur_ident: inspector::Cursor) -> [Edit] {
    let mutable id = assert_as<&ast::Ident>(cur_ident.node())
    let cur_spec = cur_ident.parent()
    let mutable spec = assert_as<&ast::ValueSpec>(cur_spec.node())
    let declares_other_names = slices::contains_func(spec.names, function(name: &ast::Ident) -> boolean {
        return name != id and name.name != "_"
    })
    let no_rhs_effects = not slices::contains_func(spec.values, function(rhs: ast::Expr) -> boolean {
        return not typesinternal::no_effects(info, rhs)
    })
    if not declares_other_names and no_rhs_effects {
        return delete_spec(tok_file, cur_spec)
    }
    let index = cur_ident.parent_edge_index()
    if spec.values.length() == 0 {
        let mutable pos: token::Pos = 0
        let mutable end: token::Pos = 0
        if index == spec.names.length() - 1 {
            pos = spec.names[index - 1].end()
            end = spec.names[index].end()
        } else {
            pos = spec.names[index].pos()
            end = spec.names[index + 1].pos()
        }
        return [Edit { pos: pos, end: end }]
    }
    if spec.names.length() == spec.values.length() and typesinternal::no_effects(info, spec.values[index]) {
        if index == spec.names.length() - 1 {
            return [Edit { pos: spec.names[index - 1].end(), end: spec.names[index].end() }, Edit { pos: spec.values[index - 1].end(), end: spec.values[index].end() }]
        } else {
            return [Edit { pos: spec.names[index].pos(), end: spec.names[index + 1].pos() }, Edit { pos: spec.values[index].pos(), end: spec.values[index + 1].pos() }]
        }
    }
    return [Edit { pos: id.pos(), end: id.end(), new_text: "_" as [byte] }]
}

// Precondition: curId is Ident beneath AssignStmt.Lhs.
// See also `delete_var_from_value_spec`, which has parallel structure.
function delete_var_from_assign_stmt(tok_file: &token::File, info: &types::Info, cur_ident: inspector::Cursor) -> [Edit] {
    let mutable id = assert_as<&ast::Ident>(cur_ident.node())
    let cur_stmt = cur_ident.parent()
    let assign = assert_as<&ast::AssignStmt>(cur_stmt.node())
    let declares_other_names = slices::contains_func(assign.lhs, function(lhs: ast::Expr) -> boolean {
        let (lhs_id, ok) = try_as<&ast::Ident>(lhs)
        return ok and lhs_id != id and lhs_id.name != "_"
    })
    let no_rhs_effects = not slices::contains_func(assign.rhs, function(rhs: ast::Expr) -> boolean {
        return not typesinternal::no_effects(info, rhs)
    })
    if not declares_other_names and no_rhs_effects {
        {
            let edits = delete_stmt(tok_file, cur_stmt)
            if edits != nil {
                return edits
            }
        }
    }
    let index = cur_ident.parent_edge_index()
    if assign.lhs.length() > 1 and assign.lhs.length() == assign.rhs.length() and typesinternal::no_effects(info, assign.rhs[index]) {
        if index == assign.lhs.length() - 1 {
            return [Edit { pos: assign.lhs[index - 1].end(), end: assign.lhs[index].end() }, Edit { pos: assign.rhs[index - 1].end(), end: assign.rhs[index].end() }]
        } else {
            return [Edit { pos: assign.lhs[index].pos(), end: assign.lhs[index + 1].pos() }, Edit { pos: assign.rhs[index].pos(), end: assign.rhs[index + 1].pos() }]
        }
    }
    let mutable edits: [Edit] = [Edit { pos: id.pos(), end: id.end(), new_text: "_" as [byte] }]
    if not declares_other_names {
        edits = edits.appending(Edit { pos: assign.tok_pos, end: assign.tok_pos + (":=".length() as token::Pos), new_text: "=" as [byte] })
    }
    return edits
}

// delete_spec returns edits to delete the {Type,Value}Spec identified by curSpec.
// TODO(adonovan): add test suite. Test for consts as well.
export function delete_spec(tok_file: &token::File, cur_spec: inspector::Cursor) -> [Edit] {
    let spec = assert_as<ast::Spec>(cur_spec.node())
    let cur_decl = cur_spec.parent()
    let decl = assert_as<&ast::GenDecl>(cur_decl.node())
    if decl.specs.length() == 1 {
        return delete_decl(tok_file, cur_decl)
    }
    let index = cur_spec.parent_edge_index()
    let mutable pos = spec.pos()
    let mutable end = spec.end()
    {
        let mutable doc = astutil::doc_comment(spec)
        if doc != nil {
            pos = doc.pos()
        }
    }
    if index == decl.specs.length() - 1 {
        {
            let mutable c = eol_comment(spec)
            if c != nil {
                end = c.end()
            }
        }
    } else {
        end = decl.specs[index + 1].pos()
    }
    return [Edit { pos: pos, end: end }]
}

// delete_decl returns edits to delete the ast.Decl identified by curDecl.
// TODO(adonovan): add test suite.
export function delete_decl(tok_file: &token::File, cur_decl: inspector::Cursor) -> [Edit] {
    let decl = assert_as<ast::Decl>(cur_decl.node())
    let ek = cur_decl.parent_edge_kind()
    when ek is {
        edge::DECL_STMT_DECL => {
            return delete_stmt(tok_file, cur_decl.parent())
        }
        edge::FILE_DECLS => {
            let mutable pos = decl.pos()
            let mutable end = decl.end()
            {
                let mutable doc = astutil::doc_comment(decl)
                if doc != nil {
                    pos = doc.pos()
                }
            }
            let file = assert_as<&ast::File>(cur_decl.parent().node())
            let line_of = tok_file.line
            let decl_end_line = line_of(decl.end())
            for cg in file.comments {
                for c in cg.list {
                    if c.pos() < end {
                        continue
                    }
                    let comment_end_line = line_of(c.end())
                    if comment_end_line > decl_end_line {
                        break
                    } else if line_of(c.pos()) == decl_end_line and comment_end_line == decl_end_line {
                        end = c.end()
                    }
                }
            }
            return [Edit { pos: pos, end: end }]
        }
        _ => {
            panic(fmt::sprintf("Decl parent is %v, want DeclStmt or File", ek))
        }
    }
}

// find leftmost Pos bigger than start and rightmost less than end
function filter_pos(nds: [&ast::Comment], start: token::Pos, end: token::Pos) -> (token::Pos, token::Pos, boolean) {
    let mutable l = end
    let mutable r = token::NO_POS
    let mutable ok = false
    for n in nds {
        if n.pos() > start and n.pos() < l {
            l = n.pos()
            ok = true
        }
        if n.end() <= end and n.end() > r {
            r = n.end()
            ok = true
        }
    }
    return (l, r, ok)
}

// delete_stmt returns the edits to remove the `ast::Stmt` identified by
// curStmt if it recognizes the context. It returns nil otherwise.
// TODO(pjw, adonovan): it should not return nil, it should return an error
// DeleteStmt is called with just the AST so it has trouble deciding if
// a comment is associated with the statement to be deleted. For instance,
// for /*A*/ init()/*B*/;/*C/cond()/*D/;/*E*/post() /*F*/ { /*G*/}
// comment B and C are indistinguishable, as are D and E. That is, as the
// AST does not say where the semicolons are, B and C could go either
// with the init() or the cond(), so cannot be removed safely. The same
// is true for D, E, and the post(). (And there are other similar cases.)
// But the other comments can be removed as they are unambiguously
// associated with the statement being deleted. In particular,
// it removes whole lines like
// stmt // comment
export function delete_stmt(mutable file: &token::File, cur_stmt: inspector::Cursor) -> [Edit] {
    let stmt = assert_as<ast::Stmt>(cur_stmt.node())
    let tok_file = file
    let line_of = tok_file.line
    let stmt_start_line = line_of(stmt.pos())
    let stmt_end_line = line_of(stmt.end())
    let mutable left_syntax: token::Pos = 0
    let mutable right_syntax: token::Pos = 0
    let mutable left_comments: [&ast::Comment] = nil
    let mutable right_comments: [&ast::Comment] = nil
    let use = function(left: token::Pos, right: token::Pos) {
        if line_of(left) == stmt_start_line {
            left_syntax = left
        }
        if line_of(right) == stmt_end_line {
            right_syntax = right
        }
    }
    label 'big:
    for cg in astutil::enclosing_file(cur_stmt).comments {
        for co in cg.list {
            if line_of(co.end()) < stmt_start_line {
                continue
            } else if line_of(co.pos()) > stmt_end_line {
                break 'big
            }
            if line_of(co.end()) == stmt_start_line and co.end() <= stmt.pos() {
                left_comments = left_comments.appending(co)
            } else if line_of(co.pos()) == stmt_end_line and co.pos() >= stmt.end() {
                right_comments = right_comments.appending(co)
            }
        }
    }
    let mutable left_stmt: token::Pos = 0
    let mutable right_stmt: token::Pos = 0
    let mutable in_stmt_list = false
    let cur_parent = cur_stmt.parent()
    when cur_parent.node() is {
        &ast::BlockStmt as parent => {
            use(parent.lbrace, parent.rbrace)
            in_stmt_list = true
        }
        &ast::CaseClause as parent => {
            use(parent.colon, (assert_as<&ast::BlockStmt>(cur_stmt.parent().parent().node())).rbrace)
            in_stmt_list = true
        }
        &ast::CommClause as parent => {
            if parent.comm == stmt {
                return nil
            }
            use(parent.colon, (assert_as<&ast::BlockStmt>(cur_stmt.parent().parent().node())).rbrace)
            in_stmt_list = true
        }
        &ast::ForStmt as parent => {
            use(parent.for, parent.body.lbrace)
            if parent.init != nil and parent.cond != nil and stmt == parent.init and line_of(parent.cond.pos()) == line_of(stmt.end()) {
                right_stmt = parent.cond.pos()
            } else if parent.post != nil and parent.cond != nil and stmt == parent.post and line_of(parent.cond.end()) == line_of(stmt.pos()) {
                left_stmt = parent.cond.end()
            }
        }
        &ast::IfStmt as parent => {
            when stmt is {
                parent.init => {
                    use(parent.if, parent.body.lbrace)
                }
                parent.else => {
                    return nil
                }
            }
        }
        &ast::SwitchStmt as parent => {
            use(parent.switch, parent.body.lbrace)
        }
        &ast::TypeSwitchStmt as parent => {
            if stmt == parent.assign {
                return nil
            }
            use(parent.switch, parent.body.lbrace)
        }
        _ => {
            return nil
        }
    }
    if in_stmt_list {
        {
            let (prev, found) = cur_stmt.prev_sibling()
            if found and line_of(prev.node().end()) == stmt_start_line {
                {
                    let (_, ok) = try_as<ast::Stmt>(prev.node())
                    if ok {
                        left_stmt = prev.node().end()
                    }
                }
            }
        }
        {
            let (next, found) = cur_stmt.next_sibling()
            if found and line_of(next.node().pos()) == stmt_end_line {
                right_stmt = next.node().pos()
            }
        }
    }
    let mutable left_edit: token::Pos = 0
    let mutable right_edit: token::Pos = 0
    if left_stmt.is_valid() {
        left_edit = stmt.pos()
    } else if left_syntax.is_valid() {
        {
            let (a, _, ok) = filter_pos(left_comments, left_syntax, stmt.pos())
            if ok {
                left_edit = a
            } else {
                left_edit = stmt.pos()
            }
        }
    } else {
        {
            left_edit = stmt.pos()
            while line_of(left_edit) == stmt_start_line {
                left_edit -= 1
            }
        }
        if left_edit < stmt.pos() {
            left_edit += 1
        }
    }
    if right_stmt.is_valid() {
        right_edit = stmt.end()
    } else if right_syntax.is_valid() {
        {
            let (_, b, ok) = filter_pos(right_comments, stmt.end(), right_syntax)
            if ok {
                right_edit = b
            } else {
                right_edit = stmt.end()
            }
        }
    } else {
        let fend = (file.base() as token::Pos) + (file.size() as token::Pos)
        {
            right_edit = stmt.end()
            while fend >= right_edit and line_of(right_edit) == stmt_end_line {
                right_edit += 1
            }
        }
        if left_syntax.is_valid() or left_stmt.is_valid() {
            right_edit -= 1
        }
    }
    return [Edit { pos: left_edit, end: right_edit }]
}

// delete_unused_vars computes the edits required to delete the
// declarations of any local variables whose last uses are in the
// curDelend subtree, which is about to be deleted.
export function delete_unused_vars(mutable index: &typeindex::Index, info: &types::Info, tok_file: &token::File, cur_delend: inspector::Cursor) -> [Edit] {
    let mutable delcount = ({&types::Var: integer})::new()
    for cur_id in cur_delend.preorder(nil as &ast::Ident) {
        let id = assert_as<&ast::Ident>(cur_id.node())
        {
            let (v, ok) = try_as<&types::Var>(info.uses[id])
            if ok and typesinternal::get_var_kind(v) == typesinternal::LOCAL_VAR {
                delcount[v] += 1
            }
        }
    }
    let mutable edits: [Edit] = nil
    for (v, count) in delcount {
        if slices::collect(index.uses(v)).length() == count {
            {
                let (cur_def_id, ok) = index.def(v)
                if ok {
                    edits = edits.extend(delete_var(tok_file, info, cur_def_id))
                }
            }
        }
    }
    return edits
}

function eol_comment(n: ast::Node) -> &ast::CommentGroup {
    when n is {
        &ast::GenDecl as n => {
            if not n.tok_pos.is_valid() and n.specs.length() == 1 {
                return eol_comment(n.specs[0])
            }
        }
        &ast::ValueSpec as n => {
            return n.comment
        }
        &ast::TypeSpec as n => {
            return n.comment
        }
    }
    return nil
}

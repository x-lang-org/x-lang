// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/html/template/escape.x
module template

import bytes
import fmt
import html
import internal.godebug
import io
import maps
import regexp
import text.template
import text.template.parse

// escape_template rewrites the named template, which must be
// associated with t, to guarantee that the output of any of the named
// templates is properly escaped. If no error is returned, then the named templates have
// been modified. Otherwise the named templates have been rendered
// unusable.
function escape_template(mutable tmpl: &Template, node: parse::Node, name: string) -> Error {
    let (mutable c, _) = tmpl.name_space.esc.escape_tree(Context {}, node, name, 0)
    let mutable err: Error = nil
    if c.err != nil {
        (err, c.err.name) = (c.err, name)
    } else if c.state != STATE_TEXT {
        err = &ErrorValue {
            error_code: ERR_END_CONTEXT,
            node: nil,
            name: name,
            line: 0,
            description: fmt::sprintf("ends in a non-text context: %v", c),
        }
    }
    if err != nil {
        {
            let mutable t = tmpl.name_space.set[name]
            if t != nil {
                t.escape_err = err
                t.text.tree = nil
                t.tree = nil
            }
        }
        return err
    }
    tmpl.name_space.esc.commit()
    {
        let mutable t = tmpl.name_space.set[name]
        if t != nil {
            t.escape_err = escape_ok
            t.tree = t.text.tree
        }
    }
    return nil
}

// eval_args formats the list of arguments into a string. It is equivalent to
// fmt.Sprint(args...), except that it dereferences all pointers.
function eval_args(mutable args: [any]...) -> string {
    if args.length() == 1 {
        {
            let (s, ok) = try_as<string>(args[0])
            if ok {
                return s
            }
        }
    }
    for (i, arg) in args {
        args[i] = indirect_to_stringer_or_error(arg)
    }
    return fmt::sprint(args...)
}

// func_map maps command names to functions that render their inputs safe.
let func_map: template::FuncMap = {
    "_html_template_attrescaper": attr_escaper,
    "_html_template_commentescaper": comment_escaper,
    "_html_template_cssescaper": css_escaper,
    "_html_template_cssvaluefilter": css_value_filter,
    "_html_template_htmlnamefilter": html_name_filter,
    "_html_template_htmlescaper": html_escaper_inner,
    "_html_template_jsregexpescaper": js_regexp_escaper,
    "_html_template_jsstrescaper": js_str_escaper,
    "_html_template_jstmpllitescaper": js_tmpl_lit_escaper,
    "_html_template_jsvalescaper": js_val_escaper,
    "_html_template_nospaceescaper": html_nospace_escaper,
    "_html_template_rcdataescaper": rcdata_escaper,
    "_html_template_srcsetescaper": srcset_filter_and_escaper,
    "_html_template_urlescaper": url_escaper,
    "_html_template_urlfilter": url_filter,
    "_html_template_urlnormalizer": url_normalizer,
    "_eval_args_": eval_args,
}

// Escaper collects type inferences about templates and changes needed to make
// templates injection safe.
struct Escaper {
    ns: &NameSpace,
    output: {string: Context},
    derived: {string: &template::Template},
    called: {string: boolean},
    action_node_edits: {&parse::ActionNode: [string]},
    template_node_edits: {&parse::TemplateNode: string},
    text_node_edits: {&parse::TextNode: [byte]},
    range_context: &RangeContext,
}

// RangeContext holds information about the current range loop.
struct RangeContext {
    outer: &RangeContext,
    breaks: [Context],
    continues: [Context],
}

// make_escaper creates a blank escaper for the given set.
function make_escaper(n: &NameSpace) -> Escaper {
    return Escaper {
        ns: n,
        output: ({string: Context})::new(),
        derived: ({string: &template::Template})::new(),
        called: ({string: boolean})::new(),
        action_node_edits: ({&parse::ActionNode: [string]})::new(),
        template_node_edits: ({&parse::TemplateNode: string})::new(),
        text_node_edits: ({&parse::TextNode: [byte]})::new(),
        range_context: nil,
    }
}

// FILTER_FAILSAFE is an innocuous word that is emitted in place of unsafe values
// by sanitizer functions. It is not a keyword in any programming language,
// contains no special characters, is not empty, and when it appears in output
// it is distinct enough that a developer can find the source of the problem
// via a search engine.
const FILTER_FAILSAFE = "ZgotmplZ"

// Escaper.escape escapes a template node.
function (mutable e: &Escaper).escape(mutable c: Context, n: parse::Node) -> Context {
    when n is {
        &parse::ActionNode as n => {
            return e.escape_action(c, n)
        }
        &parse::BreakNode as n => {
            c.n = n
            e.range_context.breaks = e.range_context.breaks.appending(c)
            return Context { state: STATE_DEAD }
        }
        &parse::CommentNode => {
            return c
        }
        &parse::ContinueNode as n => {
            c.n = n
            e.range_context.continues = e.range_context.continues.appending(c)
            return Context { state: STATE_DEAD }
        }
        &parse::IfNode as n => {
            return e.escape_branch(c, &n.branch_node, "if")
        }
        &parse::ListNode as n => {
            return e.escape_list(c, n)
        }
        &parse::RangeNode as n => {
            return e.escape_branch(c, &n.branch_node, "range")
        }
        &parse::TemplateNode as n => {
            return e.escape_template(c, n)
        }
        &parse::TextNode as n => {
            return e.escape_text(c, n)
        }
        &parse::WithNode as n => {
            return e.escape_branch(c, &n.branch_node, "with")
        }
    }
    panic("escaping " + n.string() + " is unimplemented")
}

let debug_allow_action_js_tmpl = godebug::new("jstmpllitinterp")

let mutable htmlmetacontenturlescape = godebug::new("htmlmetacontenturlescape")

// Escaper.escape_action escapes an action template node.
function (mutable e: &Escaper).escape_action(mutable c: Context, n: &parse::ActionNode) -> Context {
    if n.pipe.decl.length() != 0 {
        return c
    }
    c = nudge(c)
    for (pos, id_node) in n.pipe.cmds {
        let (node, ok) = try_as<&parse::IdentifierNode>(id_node.args[0])
        if not ok {
            continue
        }
        let ident = node.ident
        {
            let (_, ok) = predefined_escapers[ident]
            if ok {
                if pos < n.pipe.cmds.length() - 1 or (c.state == STATE_ATTR and c.delim == DELIM_SPACE_OR_TAG_END and ident == "html") {
                    return Context { state: STATE_ERROR, err: errorf(ERR_PREDEFINED_ESCAPER, n, n.line, "predefined escaper %q disallowed in template", ident) }
                }
            }
        }
    }
    let mutable s = ([string])::with_capacity(3)
    when c.state is {
        STATE_ERROR => {
            return c
        }
        STATE_URL | STATE_CSS_DQ_STR | STATE_CSS_SQ_STR | STATE_CSS_DQ_URL | STATE_CSS_SQ_URL | STATE_CSSURL => {
            when c.url_part is {
                URL_PART_NONE => {
                    s = s.appending("_html_template_urlfilter")
                    {
                        when c.state is {
                            STATE_CSS_DQ_STR | STATE_CSS_SQ_STR => {
                                s = s.appending("_html_template_cssescaper")
                            }
                            _ => {
                                s = s.appending("_html_template_urlnormalizer")
                            }
                        }
                    }
                }
                URL_PART_PRE_QUERY => {
                    when c.state is {
                        STATE_CSS_DQ_STR | STATE_CSS_SQ_STR => {
                            s = s.appending("_html_template_cssescaper")
                        }
                        _ => {
                            s = s.appending("_html_template_urlnormalizer")
                        }
                    }
                }
                URL_PART_QUERY_OR_FRAG => {
                    s = s.appending("_html_template_urlescaper")
                }
                URL_PART_UNKNOWN => {
                    return Context { state: STATE_ERROR, err: errorf(ERR_AMBIG_CONTEXT, n, n.line, "%s appears in an ambiguous context within a URL", n) }
                }
                _ => {
                    panic(c.url_part.string())
                }
            }
        }
        STATE_META_CONTENT => {
        }
        STATE_META_CONTENT_URL => {
            if htmlmetacontenturlescape.value() != "0" {
                s = s.appending("_html_template_urlfilter")
            } else {
                htmlmetacontenturlescape.inc_non_default()
            }
        }
        STATE_JS => {
            s = s.appending("_html_template_jsvalescaper")
            c.js_ctx = JS_CTX_DIV_OP
        }
        STATE_JS_DQ_STR | STATE_JS_SQ_STR => {
            s = s.appending("_html_template_jsstrescaper")
        }
        STATE_JS_TMPL_LIT => {
            s = s.appending("_html_template_jstmpllitescaper")
        }
        STATE_JS_REGEXP => {
            s = s.appending("_html_template_jsregexpescaper")
        }
        STATE_CSS => {
            s = s.appending("_html_template_cssvaluefilter")
        }
        STATE_TEXT => {
            s = s.appending("_html_template_htmlescaper")
        }
        STATE_RCDATA => {
            s = s.appending("_html_template_rcdataescaper")
        }
        STATE_ATTR => {
        }
        STATE_ATTR_NAME | STATE_TAG => {
            c.state = STATE_ATTR_NAME
            s = s.appending("_html_template_htmlnamefilter")
        }
        STATE_SRCSET => {
            s = s.appending("_html_template_srcsetescaper")
        }
        _ => {
            if is_comment(c.state) {
                s = s.appending("_html_template_commentescaper")
            } else {
                panic("unexpected state " + c.state.string())
            }
        }
    }
    when c.delim is {
        DELIM_NONE => {
        }
        DELIM_SPACE_OR_TAG_END => {
            s = s.appending("_html_template_nospaceescaper")
        }
        _ => {
            s = s.appending("_html_template_attrescaper")
        }
    }
    e.edit_action_node(n, s)
    return c
}

// ensure_pipeline_contains ensures that the pipeline ends with the commands with
// the identifiers in s in order. If the pipeline ends with a predefined escaper
// (i.e. "html" or "urlquery"), merge it with the identifiers in s.
function ensure_pipeline_contains(mutable p: &parse::PipeNode, mutable s: [string]) {
    if s.length() == 0 {
        return
    }
    let mutable pipeline_len = p.cmds.length()
    if pipeline_len > 0 {
        let mutable last_cmd = p.cmds[pipeline_len - 1]
        {
            let (id_node, ok) = try_as<&parse::IdentifierNode>(last_cmd.args[0])
            if ok {
                {
                    let esc = id_node.ident
                    if predefined_escapers[esc] {
                        if p.cmds.length() == 1 and last_cmd.args.length() > 1 {
                            last_cmd.args[0] = parse::new_identifier("_eval_args_").set_tree(nil).set_pos(last_cmd.args[0].position())
                            p.cmds = append_cmd(p.cmds, new_ident_cmd(esc, p.pos.position()))
                            pipeline_len += 1
                        }
                        let mutable dup = false
                        for (i, escaper) in s {
                            if esc_fns_eq(esc, escaper) {
                                s[i] = id_node.ident
                                dup = true
                            }
                        }
                        if dup {
                            pipeline_len -= 1
                        }
                    }
                }
            }
        }
    }
    let mutable new_cmds = ([&parse::CommandNode])::with_length_and_capacity(pipeline_len, pipeline_len + s.length())
    let mutable inserted_idents = ({string: boolean})::new()
    {
        let mutable i = 0
        while i < pipeline_len {
            let cmd = p.cmds[i]
            new_cmds[i] = cmd
            {
                let (id_node, ok) = try_as<&parse::IdentifierNode>(cmd.args[0])
                if ok {
                    inserted_idents[normalize_esc_fn(id_node.ident)] = true
                }
            }
            i += 1
        }
    }
    for name in s {
        if not inserted_idents[normalize_esc_fn(name)] {
            new_cmds = append_cmd(new_cmds, new_ident_cmd(name, p.pos.position()))
        }
    }
    p.cmds = new_cmds
}

// predefined_escapers contains template predefined escapers that are equivalent
// to some contextual escapers. Keep in sync with equivEscapers.
let predefined_escapers: {string: boolean} = { "html": true, "urlquery": true }

// equiv_escapers matches contextual escapers to equivalent predefined
// template escapers.
let equiv_escapers: {string: string} = {
    "_html_template_attrescaper": "html",
    "_html_template_htmlescaper": "html",
    "_html_template_rcdataescaper": "html",
    "_html_template_urlescaper": "urlquery",
    "_html_template_urlnormalizer": "urlquery",
}

// esc_fns_eq reports whether the two escaping functions are equivalent.
function esc_fns_eq(a: string, b: string) -> boolean {
    return normalize_esc_fn(a) == normalize_esc_fn(b)
}

// normalizeEscFn(a) is equal to normalizeEscFn(b) for any pair of names of
// escaper functions a and b that are equivalent.
function normalize_esc_fn(e: string) -> string {
    {
        let norm = equiv_escapers[e]
        if norm != "" {
            return norm
        }
    }
    return e
}

// redundantFuncs[a][b] implies that funcMap[b](funcMap[a](x)) == funcMap[a](x)
// for all x.
let redundant_funcs: {string: {string: boolean}} = {
    "_html_template_commentescaper": { "_html_template_attrescaper": true, "_html_template_htmlescaper": true },
    "_html_template_cssescaper": { "_html_template_attrescaper": true },
    "_html_template_jsregexpescaper": { "_html_template_attrescaper": true },
    "_html_template_jsstrescaper": { "_html_template_attrescaper": true },
    "_html_template_jstmpllitescaper": { "_html_template_attrescaper": true },
    "_html_template_urlescaper": { "_html_template_urlnormalizer": true },
}

// append_cmd appends the given command to the end of the command pipeline
// unless it is redundant with the last command.
function append_cmd(cmds: [&parse::CommandNode], cmd: &parse::CommandNode) -> [&parse::CommandNode] {
    {
        let n = cmds.length()
        if n != 0 {
            let (last, ok_last) = try_as<&parse::IdentifierNode>(cmds[n - 1].args[0])
            let (next, ok_next) = try_as<&parse::IdentifierNode>(cmd.args[0])
            if ok_last and ok_next and redundant_funcs[last.ident][next.ident] {
                return cmds
            }
        }
    }
    return cmds.appending(cmd)
}

// new_ident_cmd produces a command containing a single identifier node.
function new_ident_cmd(identifier: string, pos: parse::Pos) -> &parse::CommandNode {
    return &parse::CommandNode { node_type: parse::NODE_COMMAND, args: [parse::new_identifier(identifier).set_tree(nil).set_pos(pos)] }
}

// nudge returns the context that would result from following empty string
// transitions from the input context.
// For example, parsing:
// `<a href=`
// will end in context{stateBeforeValue, attrURL}, but parsing one extra character:
// `<a href=x`
// will end in context{stateURL, delimSpaceOrTagEnd, ...}.
// There are two transitions that happen when the 'x' is seen:
// (1) Transition from a before-value state to a start-of-value state without
// consuming any character.
// (2) Consume 'x' and transition past the first value character.
// In this case, nudging produces the context after (1) happens.
function nudge(mutable c: Context) -> Context {
    when c.state is {
        STATE_TAG => {
            c.state = STATE_ATTR_NAME
        }
        STATE_BEFORE_VALUE => {
            (c.state, c.delim, c.attr) = (attr_start_states[c.attr], DELIM_SPACE_OR_TAG_END, ATTR_NONE)
        }
        STATE_AFTER_NAME => {
            (c.state, c.attr) = (STATE_ATTR_NAME, ATTR_NONE)
        }
    }
    return c
}

// join joins the two contexts of a branch template node. The result is an
// error context if either of the input contexts are error contexts, or if the
// input contexts differ.
function join(a: Context, b: Context, node: parse::Node, node_name: string) -> Context {
    if a.state == STATE_ERROR {
        return a
    }
    if b.state == STATE_ERROR {
        return b
    }
    if a.state == STATE_DEAD {
        return b
    }
    if b.state == STATE_DEAD {
        return a
    }
    if a.eq(b) {
        return a
    }
    let mutable c = a
    c.url_part = b.url_part
    if c.eq(b) {
        c.url_part = URL_PART_UNKNOWN
        return c
    }
    c = a
    c.js_ctx = b.js_ctx
    if c.eq(b) {
        c.js_ctx = JS_CTX_UNKNOWN
        return c
    }
    {
        let c = nudge(a)
        let d = nudge(b)
        if not (c.eq(a) and d.eq(b)) {
            {
                let e = join(c, d, node, node_name)
                if e.state != STATE_ERROR {
                    return e
                }
            }
        }
    }
    return Context { state: STATE_ERROR, err: errorf(ERR_BRANCH_END, node, 0, "{{%s}} branches end in different contexts: %v, %v", node_name, a, b) }
}

// Escaper.escape_branch escapes a branch template node: "if", "range" and "with".
function (mutable e: &Escaper).escape_branch(c: Context, n: &parse::BranchNode, node_name: string) -> Context {
    if node_name == "range" {
        e.range_context = &RangeContext { outer: e.range_context }
    }
    let mutable c0 = e.escape_list(c.clone(), n.list)
    if node_name == "range" {
        if c0.state != STATE_ERROR {
            c0 = join_range(c0, e.range_context)
        }
        e.range_context = e.range_context.outer
        if c0.state == STATE_ERROR {
            return c0
        }
        e.range_context = &RangeContext { outer: e.range_context }
        let (c1, _) = e.escape_list_conditionally(c0, n.list, nil)
        c0 = join(c0, c1, n, node_name)
        if c0.state == STATE_ERROR {
            e.range_context = e.range_context.outer
            c0.err.line = n.line
            c0.err.description = "on range loop re-entry: " + c0.err.description
            return c0
        }
        c0 = join_range(c0, e.range_context)
        e.range_context = e.range_context.outer
        if c0.state == STATE_ERROR {
            return c0
        }
    }
    let c1 = e.escape_list(c.clone(), n.else_list)
    return join(c0, c1, n, node_name)
}

function join_range(mutable c0: Context, rc: &RangeContext) -> Context {
    for c in rc.breaks {
        c0 = join(c0, c, c.n, "range")
        if c0.state == STATE_ERROR {
            c0.err.line = (assert_as<&parse::BreakNode>(c.n)).line
            c0.err.description = "at range loop break: " + c0.err.description
            return c0
        }
    }
    for c in rc.continues {
        c0 = join(c0, c, c.n, "range")
        if c0.state == STATE_ERROR {
            c0.err.line = (assert_as<&parse::ContinueNode>(c.n)).line
            c0.err.description = "at range loop continue: " + c0.err.description
            return c0
        }
    }
    return c0
}

// Escaper.escape_list escapes a list template node.
function (mutable e: &Escaper).escape_list(mutable c: Context, n: &parse::ListNode) -> Context {
    if n == nil {
        return c
    }
    for m in n.nodes {
        c = e.escape(c, m)
        if c.state == STATE_DEAD {
            break
        }
    }
    return c
}

// Escaper.escape_list_conditionally escapes a list node but only preserves edits and
// inferences in e if the inferences and output context satisfy filter.
// It returns the best guess at an output context, and the result of the filter
// which is the same as whether e was updated.
function (mutable e: &Escaper).escape_list_conditionally(mutable c: Context, n: &parse::ListNode, filter: (&Escaper, Context) -> boolean) -> (Context, boolean) {
    let mutable e1 = make_escaper(e.ns)
    e1.range_context = e.range_context
    maps::copy(e1.output, e.output)
    c = e1.escape_list(c, n)
    let ok = filter != nil and filter(&e1, c)
    if ok {
        maps::copy(e.output, e1.output)
        maps::copy(e.derived, e1.derived)
        maps::copy(e.called, e1.called)
        for (k, v) in e1.action_node_edits {
            e.edit_action_node(k, v)
        }
        for (k, v) in e1.template_node_edits {
            e.edit_template_node(k, v)
        }
        for (k, v) in e1.text_node_edits {
            e.edit_text_node(k, v)
        }
    }
    return (c, ok)
}

// Escaper.escape_template escapes a {{template}} call node.
function (mutable e: &Escaper).escape_template(mutable c: Context, n: &parse::TemplateNode) -> Context {
    let (_re_0_0, name) = e.escape_tree(c, n, n.name, n.line)
    c = _re_0_0
    if name != n.name {
        e.edit_template_node(n, name)
    }
    return c
}

// Escaper.escape_tree escapes the named template starting in the given context as
// necessary and returns its output context.
function (mutable e: &Escaper).escape_tree(c: Context, node: parse::Node, name: string, line: integer) -> (Context, string) {
    let dname = c.mangle(name)
    e.called[dname] = true
    {
        let (out, ok) = e.output[dname]
        if ok {
            return (out, dname)
        }
    }
    let mutable t = e.template(name)
    if t == nil {
        if e.ns.set[name] != nil {
            return (Context { state: STATE_ERROR, err: errorf(ERR_NO_SUCH_TEMPLATE, node, line, "%q is an incomplete or empty template", name) }, dname)
        }
        return (Context { state: STATE_ERROR, err: errorf(ERR_NO_SUCH_TEMPLATE, node, line, "no such template %q", name) }, dname)
    }
    if dname != name {
        let mutable dt = e.template(dname)
        if dt == nil {
            dt = template::new(dname)
            dt.tree = &parse::Tree { name: dname, root: t.tree.root.copy_list() }
            e.derived[dname] = dt
        }
        t = dt
    }
    return (e.compute_out_ctx(c, t), dname)
}

// Escaper.compute_out_ctx takes a template and its start context and computes the output
// context while storing any inferences in e.
function (mutable e: &Escaper).compute_out_ctx(c: Context, mutable t: &template::Template) -> Context {
    let (mutable c1, mutable ok) = e.escape_template_body(c, t)
    if not ok {
        {
            let (c2, ok2) = e.escape_template_body(c1, t)
            if ok2 {
                (c1, ok) = (c2, true)
            }
        }
    }
    if not ok and c1.state != STATE_ERROR {
        return Context { state: STATE_ERROR, err: errorf(ERR_OUTPUT_CONTEXT, t.tree.root, 0, "cannot compute output context for template %s", t.name()) }
    }
    return c1
}

// Escaper.escape_template_body escapes the given template assuming the given output
// context, and returns the best guess at the output context and whether the
// assumption was correct.
function (mutable e: &Escaper).escape_template_body(c: Context, mutable t: &template::Template) -> (Context, boolean) {
    let filter = function(e1: &Escaper, c1: Context) -> boolean {
        if c1.state == STATE_ERROR {
            return false
        }
        if not e1.called[t.name()] {
            return true
        }
        return c.eq(c1)
    }
    e.output[t.name()] = c
    return e.escape_list_conditionally(c, t.tree.root, filter)
}

// delim_ends maps each delim to a string of characters that terminate it.
let delim_ends = ([string; 4]) { "", "\"", "'", " \t\n\f\r>" }

// Per WHATWG HTML specification, section 4.12.1.3, there are extremely
// complicated rules for how to handle the set of opening tags <!--,
// <script, and </script when they appear in JS literals (i.e. strings,
// regexs, and comments). The specification suggests a simple solution,
// rather than implementing the arcane ABNF, which involves simply escaping
// the opening bracket with \x3C. We use the below regex for this, since it
// makes doing the case-insensitive find-replace much simpler.
let mutable special_script_tag_re = regexp::must_compile("(?i)<(script|/script|!--)")

let special_script_tag_replacement = "\\x3C$1" as [byte]

function contains_special_script_tag(s: [byte]) -> boolean {
    return special_script_tag_re.match(s)
}

function escape_special_script_tags(s: [byte]) -> [byte] {
    return special_script_tag_re.replace_all(s, special_script_tag_replacement)
}

let doctype_bytes = "<!DOCTYPE" as [byte]

// Escaper.escape_text escapes a text template node.
function (mutable e: &Escaper).escape_text(mutable c: Context, n: &parse::TextNode) -> Context {
    let s = n.text
    let mutable written = 0
    let mutable i = 0
    let mutable b = &bytes::Buffer {}
    while i != s.length() {
        let (c1, nread) = context_after_text(c, s[i..])
        let i1 = i + nread
        if c.state == STATE_TEXT or c.state == STATE_RCDATA {
            let mutable end = i1
            if c1.state != c.state {
                {
                    let mutable j = end - 1
                    while j >= i {
                        if s[j] == '<' {
                            end = j
                            break
                        }
                        j -= 1
                    }
                }
            }
            {
                let mutable j = i
                while j < end {
                    if s[j] == '<' and not bytes::has_prefix(bytes::to_upper(s[j..]), doctype_bytes) {
                        b.write(s[written..<j])
                        b.write_string("&lt;")
                        written = j + 1
                    }
                    j += 1
                }
            }
        } else if is_comment(c.state) and c.delim == DELIM_NONE {
            when c.state is {
                STATE_JS_BLOCK_CMT => {
                    if bytes::contains_any(s[written..<i1], "\n\r\u2028\u2029") {
                        b.write_byte('\n')
                    } else {
                        b.write_byte(' ')
                    }
                }
                STATE_CSS_BLOCK_CMT => {
                    b.write_byte(' ')
                }
            }
            written = i1
        }
        if c.state != c1.state and is_comment(c1.state) and c1.delim == DELIM_NONE {
            let mutable cs = i1 - 2
            if c1.state == STATE_HTML_CMT or c1.state == STATE_JSHTML_OPEN_CMT {
                cs -= 2
            } else if c1.state == STATE_JSHTML_CLOSE_CMT {
                cs -= 1
            }
            b.write(s[written..<cs])
            written = i1
        }
        if is_in_script_literal(c.state) and contains_special_script_tag(s[i..<i1]) {
            b.write(s[written..<i])
            b.write(escape_special_script_tags(s[i..<i1]))
            written = i1
        }
        if i == i1 and c.state == c1.state {
            panic(fmt::sprintf("infinite loop from %v to %v on %q..%q", c, c1, s[..<i], s[i..]))
        }
        (c, i) = (c1, i1)
    }
    if written != 0 and c.state != STATE_ERROR {
        if not is_comment(c.state) or c.delim != DELIM_NONE {
            b.write(n.text[written..])
        }
        e.edit_text_node(n, b.bytes())
    }
    return c
}

// context_after_text starts in context c, consumes some tokens from the front of
// s, then returns the context after those tokens and the unprocessed suffix.
function context_after_text(mutable c: Context, s: [byte]) -> (Context, integer) {
    if c.delim == DELIM_NONE {
        let (c1, i) = t_special_tag_end(c, s)
        if i == 0 {
            return (c1, 0)
        }
        return transition_func[c.state](c, s[..<i])
    }
    let mutable i = bytes::index_any(s, delim_ends[c.delim])
    if i == -1 {
        i = s.length()
    }
    if c.delim == DELIM_SPACE_OR_TAG_END {
        {
            let j = bytes::index_any(s[..<i], "\"'<=`")
            if j >= 0 {
                return (Context { state: STATE_ERROR, err: errorf(ERR_BAD_HTML, nil, 0, "%q in unquoted attr: %q", s[j..<j + 1], s[..<i]) }, s.length())
            }
        }
    }
    if i == s.length() {
        {
            let mutable u = html::unescape_string(s as string) as [byte]
            while u.length() != 0 {
                let (c1, i1) = transition_func[c.state](c, u)
                (c, u) = (c1, u[i1..])
            }
        }
        return (c, s.length())
    }
    let mutable element = c.element
    if c.state == STATE_ATTR and c.element == ELEMENT_SCRIPT and c.attr == ATTR_SCRIPT_TYPE and not is_js_type(s[..<i] as string) {
        element = ELEMENT_NONE
    }
    if c.delim != DELIM_SPACE_OR_TAG_END {
        i += 1
    }
    return (Context { state: STATE_TAG, element: element }, i)
}

// Escaper.edit_action_node records a change to an action pipeline for later commit.
function (mutable e: &Escaper).edit_action_node(n: &parse::ActionNode, cmds: [string]) {
    {
        let (_, ok) = e.action_node_edits[n]
        if ok {
            panic(fmt::sprintf("node %s shared between templates", n))
        }
    }
    e.action_node_edits[n] = cmds
}

// Escaper.edit_template_node records a change to a {{template}} callee for later commit.
function (mutable e: &Escaper).edit_template_node(n: &parse::TemplateNode, callee: string) {
    {
        let (_, ok) = e.template_node_edits[n]
        if ok {
            panic(fmt::sprintf("node %s shared between templates", n))
        }
    }
    e.template_node_edits[n] = callee
}

// Escaper.edit_text_node records a change to a text node for later commit.
function (mutable e: &Escaper).edit_text_node(n: &parse::TextNode, text: [byte]) {
    {
        let (_, ok) = e.text_node_edits[n]
        if ok {
            panic(fmt::sprintf("node %s shared between templates", n))
        }
    }
    e.text_node_edits[n] = text
}

// Escaper.commit applies changes to actions and template calls needed to contextually
// autoescape content and adds any derived templates to the set.
function (mutable e: &Escaper).commit() {
    for name in e.output.keys() {
        e.template(name).funcs(func_map)
    }
    let mutable tmpl = e.arbitrary_template()
    for t in e.derived.values() {
        {
            let (_, err) = tmpl.text.add_parse_tree(t.name(), t.tree)
            if err != nil {
                panic("error adding derived template")
            }
        }
    }
    for (n, s) in e.action_node_edits {
        ensure_pipeline_contains(n.pipe, s)
    }
    for (n, name) in e.template_node_edits {
        n.name = name
    }
    for (n, s) in e.text_node_edits {
        n.text = s
    }
    e.called = ({string: boolean})::new()
    e.action_node_edits = ({&parse::ActionNode: [string]})::new()
    e.template_node_edits = ({&parse::TemplateNode: string})::new()
    e.text_node_edits = ({&parse::TextNode: [byte]})::new()
}

// Escaper.template returns the named template given a mangled template name.
function (mutable e: &Escaper).template(name: string) -> &template::Template {
    let mutable t = e.arbitrary_template().text.lookup(name)
    if t == nil {
        t = e.derived[name]
    }
    return t
}

// Escaper.arbitrary_template returns an arbitrary template from the name space
// associated with e and panics if no templates are found.
function (e: &Escaper).arbitrary_template() -> &Template {
    for t in e.ns.set.values() {
        return t
    }
    panic("no templates in name space")
}

// html_escape writes to w the escaped HTML equivalent of the plain text data b.
export function html_escape(w: io::Writer, b: [byte]) {
    template::html_escape(w, b)
}

// html_escape_string returns the escaped HTML equivalent of the plain text data s.
export function html_escape_string(s: string) -> string {
    return template::html_escape_string(s)
}

// html_escaper returns the escaped HTML equivalent of the textual
// representation of its arguments.
export function html_escaper(args: [any]...) -> string {
    return template::html_escaper(args...)
}

// js_escape writes to w the escaped JavaScript equivalent of the plain text data b.
export function js_escape(w: io::Writer, b: [byte]) {
    template::js_escape(w, b)
}

// js_escape_string returns the escaped JavaScript equivalent of the plain text data s.
export function js_escape_string(s: string) -> string {
    return template::js_escape_string(s)
}

// js_escaper returns the escaped JavaScript equivalent of the textual
// representation of its arguments.
export function js_escaper(args: [any]...) -> string {
    return template::js_escaper(args...)
}

// url_query_escaper returns the escaped value of the textual representation of
// its arguments in a form suitable for embedding in a URL query.
export function url_query_escaper(args: [any]...) -> string {
    return template::url_query_escaper(args...)
}

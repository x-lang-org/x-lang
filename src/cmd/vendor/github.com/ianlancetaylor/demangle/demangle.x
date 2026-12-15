// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package demangle defines functions that demangle GCC/LLVM
// C++ and Rust symbol names.
// This package recognizes names that were mangled according to the C++ ABI
// defined at http://codesourcery.com/cxx-abi/ and the Rust ABI
// defined at
// https://rust-lang.github.io/rfcs/2603-rust-symbol-name-mangling-v0.html
//
// Most programs will want to call Filter or ToString.

// X 0.0.2 — src/cmd/vendor/github.com/ianlancetaylor/demangle/demangle.x
module demangle

import errors
import fmt
import strings

// err_not_mangled_name is returned by CheckedDemangle if the string does
// not appear to be a C++ symbol name.
export let err_not_mangled_name = errors::new("not a C++ or Rust mangled name")

// Option is the type of demangler options.
export type Option = integer

// The NoParams option disables demangling of function parameters.
// It only omits the parameters of the function name being demangled,
// not the parameter types of other functions that may be mentioned.
// Using the option will speed up the demangler and cause it to
// use less memory.
export const NO_PARAMS: Option = 0

// The NoTemplateParams option disables demangling of template parameters.
// This applies to both C++ and Rust.
export const NO_TEMPLATE_PARAMS: Option = 1

// The NoEnclosingParams option disables demangling of the function
// parameter types of the enclosing function when demangling a
// local name defined within a function.
export const NO_ENCLOSING_PARAMS: Option = 2

// The NoClones option disables inclusion of clone suffixes.
// NoParams implies NoClones.
export const NO_CLONES: Option = 3

// The NoRust option disables demangling of old-style Rust
// mangled names, which can be confused with C++ style mangled
// names. New style Rust mangled names are still recognized.
export const NO_RUST: Option = 4

// The Verbose option turns on more verbose demangling.
export const VERBOSE: Option = 5

// LLVM_STYLE tries to translate an AST to a string in the
// style of the LLVM demangler. This does not affect
// the parsing of the AST, only the conversion of the AST
// to a string.
export const LLVM_STYLE: Option = 6

// MAX_LENGTH_SHIFT is how we shift the MaxLength value.
const MAX_LENGTH_SHIFT = 16

// MAX_LENGTH_MASK is a mask for the maxLength value.
const MAX_LENGTH_MASK = 0x1f << MAX_LENGTH_SHIFT

// max_length returns an Option that limits the maximum length of a
// demangled string. The maximum length is expressed as a power of 2,
// so a value of 1 limits the returned string to 2 characters, and
// a value of 16 limits the returned string to 65,536 characters.
// The value must be between 1 and 30.
export function max_length(pow: integer) -> Option {
    if pow <= 0 or pow > 30 {
        panic("demangle: invalid MaxLength value")
    }
    return (pow << MAX_LENGTH_SHIFT) as Option
}

// is_max_length reports whether an Option holds a maximum length.
function is_max_length(opt: Option) -> boolean {
    return opt & MAX_LENGTH_MASK != 0
}

// max_length_inner returns the maximum length stored in an Option.
function max_length_inner(opt: Option) -> integer {
    return 1 << ((opt & MAX_LENGTH_MASK) >> MAX_LENGTH_SHIFT)
}

// filter demangles a C++ or Rust symbol name,
// returning the human-readable C++ or Rust name.
// If any error occurs during demangling, the input string is returned.
export function filter(name: string, options: [Option]...) -> string {
    let (ret, err) = to_string(name, options...)
    if err != nil {
        return name
    }
    return ret
}

// to_string demangles a C++ or Rust symbol name,
// returning a human-readable C++ or Rust name or an error.
// If the name does not appear to be a C++ or Rust symbol name at all,
// the error will be ErrNotMangledName.
export function to_string(name: string, options: [Option]...) -> (string, Error) {
    if strings::has_prefix(name, "_R") {
        return rust_to_string(name, options)
    }
    if strings::has_prefix(name, "_ZN") {
        let mutable rname = name
        {
            let pos = strings::last_index(rname, "E.")
            if pos > 0 {
                rname = rname[..<pos + 1]
            }
        }
        if strings::has_suffix(rname, "E") and rname.length() > 23 and rname[rname.length() - 20..<rname.length() - 17] == "17h" {
            let mutable no_rust = false
            for o in options {
                if o == NO_RUST {
                    no_rust = true
                    break
                }
            }
            if not no_rust {
                let (s, ok) = old_rust_to_string(rname, options)
                if ok {
                    return (s, nil)
                }
            }
        }
    }
    let (a, err) = to_ast(name, options...)
    if err != nil {
        return ("", err)
    }
    return (ast_to_string(a, options...), nil)
}

// to_ast demangles a C++ symbol name into an abstract syntax tree
// representing the symbol.
// If the NoParams option is passed, and the name has a function type,
// the parameter types are not demangled.
// If the name does not appear to be a C++ symbol name at all, the
// error will be ErrNotMangledName.
// This function does not currently support Rust symbol names.
export function to_ast(mutable name: string, mutable options: [Option]...) -> (AST, Error) {
    if strings::has_prefix(name, "_Z") {
        let (a, err) = do_demangle(name[2..], options...)
        return (a, adjust_err(err, 2))
    }
    if strings::has_prefix(name, "___Z") {
        let block = strings::last_index(name, "_block_invoke")
        if block == -1 {
            return (nil, err_not_mangled_name)
        }
        let (mutable a, err) = do_demangle(name[4..<block], options...)
        if err != nil {
            return (a, adjust_err(err, 4))
        }
        name = strings::trim_prefix(name[block..], "_block_invoke")
        if name.length() > 0 and name[0] == '_' {
            name = name[1..]
        }
        while name.length() > 0 and is_digit(name[0]) {
            name = name[1..]
        }
        if name.length() > 0 and name[0] != '.' {
            return (nil, errors::new("unparsed characters at end of mangled name"))
        }
        a = &Special { prefix: "invocation function for block in ", val: a }
        return (a, nil)
    }
    const PREFIX = "_GLOBAL_"
    if strings::has_prefix(name, PREFIX) {
        let mutable i = 0
        while i < options.length() {
            if options[i] == NO_PARAMS {
                options = options[..<i].clip().extend(options[i + 1..])
            } else {
                i += 1
            }
        }
        let (a, err) = global_c_dtor_name(name[PREFIX.length()..], options...)
        return (a, adjust_err(err, PREFIX.length()))
    }
    return (nil, err_not_mangled_name)
}

// global_c_dtor_name demangles a global constructor/destructor symbol name.
// The parameter is the string following the "_GLOBAL_" prefix.
function global_c_dtor_name(name: string, options: [Option]...) -> (AST, Error) {
    if name.length() < 4 {
        return (nil, err_not_mangled_name)
    }
    when name[0] is {
        '.' | '_' | '$' => {
        }
        _ => {
            return (nil, err_not_mangled_name)
        }
    }
    let mutable ctor: boolean = false
    when name[1] is {
        'I' => {
            ctor = true
        }
        'D' => {
            ctor = false
        }
        _ => {
            return (nil, err_not_mangled_name)
        }
    }
    if name[2] != '_' {
        return (nil, err_not_mangled_name)
    }
    if not strings::has_prefix(name[3..], "_Z") {
        return (&GlobalCDtor { ctor: ctor, key: &Name { name: name } }, nil)
    } else {
        let (a, err) = do_demangle(name[5..], options...)
        if err != nil {
            return (nil, adjust_err(err, 5))
        }
        return (&GlobalCDtor { ctor: ctor, key: a }, nil)
    }
}

// The doDemangle function is the entry point into the demangler proper.
function do_demangle(name: string, options: [Option]...) -> (mutable ret: AST, mutable err: Error) {
    defer function() {
        {
            let r = recover()
            if r != nil {
                {
                    let (de, ok) = try_as<DemangleErr>(r)
                    if ok {
                        ret = nil
                        err = de
                        return
                    }
                }
                panic(r)
            }
        }
    }()
    let mutable params = true
    let mutable clones = true
    let mutable verbose = false
    for o in options {
        when {
            o == NO_PARAMS => {
                params = false
                clones = false
            }
            o == NO_CLONES => {
                clones = false
            }
            o == VERBOSE => {
                verbose = true
            }
            o == NO_TEMPLATE_PARAMS or o == NO_ENCLOSING_PARAMS or o == LLVM_STYLE or is_max_length(o) => {
            }
            o == NO_RUST => {
            }
            _ => {
                return (nil, fmt::errorf("unrecognized demangler option %v", o))
            }
        }
    }
    let mutable st = &State { str: name, verbose: verbose }
    let mutable a = st.encoding(params, NOT_FOR_LOCAL_NAME)
    if clones {
        while st.str.length() > 1 and st.str[0] == '.' and (is_lower(st.str[1]) or st.str[1] == '_' or is_digit(st.str[1])) {
            a = st.clone_suffix(a)
        }
    }
    if clones and st.str.length() > 0 {
        st.fail("unparsed characters at end of mangled name")
    }
    return (a, nil)
}

// A state holds the current state of demangling a string.
struct State {
    str: string,
    verbose: boolean,
    off: integer,
    subs: Substitutions,
    templates: [&Template],
    lambda_template_level: integer,
    parsing_constraint: boolean,
    type_template_param_count: integer,
    non_type_template_param_count: integer,
    template_template_param_count: integer,
}

// State.copy returns a copy of the current state.
function (st: &State).copy() -> &State {
    let mutable n = &State {}
    *n = *st
    return n
}

// State.fail panics with demangleErr, to be caught in doDemangle.
function (st: &State).fail(err: string) {
    panic(DemangleErr { err: err, off: st.off })
}

// State.fail_earlier is like fail, but decrements the offset to indicate
// that the point of failure occurred earlier in the string.
function (st: &State).fail_earlier(err: string, dec: integer) {
    if st.off < dec {
        panic("internal error")
    }
    panic(DemangleErr { err: err, off: st.off - dec })
}

// State.advance advances the current string offset.
function (mutable st: &State).advance(add: integer) {
    if st.str.length() < add {
        panic("internal error")
    }
    st.str = st.str[add..]
    st.off += add
}

// State.check_char requires that the next character in the string be c, and
// advances past it.
function (mutable st: &State).check_char(c: byte) {
    if st.str.length() == 0 or st.str[0] != c {
        panic("internal error")
    }
    st.advance(1)
}

// A demangleErr is an error at a specific offset in the mangled
// string.
struct DemangleErr {
    err: string,
    off: integer,
}

// DemangleErr.error implements the builtin error interface for demangleErr.
export function (de: DemangleErr).error() -> string {
    return fmt::sprintf("%s at %d", de.err, de.off)
}

// adjust_err adjusts the position of err, if it is a demangleErr,
// and returns err.
function adjust_err(err: Error, adj: integer) -> Error {
    if err == nil {
        return nil
    }
    {
        let (mutable de, ok) = try_as<DemangleErr>(err)
        if ok {
            de.off += adj
            return de
        }
    }
    return err
}

type ForLocalNameType = integer

const FOR_LOCAL_NAME: ForLocalNameType = 0

const NOT_FOR_LOCAL_NAME: ForLocalNameType = 1

// State.encoding parses:
// encoding ::= <(function) name> <bare-function-type>
// <(data) name>
// <special-name>
function (mutable st: &State).encoding(params: boolean, local: ForLocalNameType) -> AST {
    if st.str.length() < 1 {
        st.fail("expected encoding")
    }
    if st.str[0] == 'G' or st.str[0] == 'T' {
        return st.special_name()
    }
    let (mutable a, explicit_object_parameter) = st.name()
    a = simplify(a)
    if not params {
        {
            let (mwq, ok) = try_as<&MethodWithQualifiers>(a)
            if ok {
                a = mwq.method
            }
        }
        {
            let (mutable q, ok) = try_as<&Qualified>(a)
            if ok and q.local_name {
                let mutable p = &q.name
                {
                    let (mutable da, ok) = try_as<&DefaultArg>(*p)
                    if ok {
                        p = &da.arg
                    }
                }
                {
                    let (mwq, ok) = try_as<&MethodWithQualifiers>(*p)
                    if ok {
                        *p = mwq.method
                    }
                }
            }
        }
        return a
    }
    if st.str.length() == 0 or st.str[0] == 'E' {
        return a
    }
    let (mutable mwq, _) = try_as<&MethodWithQualifiers>(a)
    let mutable find_template: (AST) -> &Template = nil
    find_template = function(check: AST) -> &Template {
        when check is {
            &Template as check => {
                return check
            }
            &Qualified as check => {
                if check.local_name {
                    return find_template(check.name)
                } else {
                    {
                        let (_, ok) = try_as<&Constructor>(check.name)
                        if ok {
                            return find_template(check.name)
                        }
                    }
                }
            }
            &MethodWithQualifiers as check => {
                return find_template(check.method)
            }
            &Constructor as check => {
                if check.base != nil {
                    return find_template(check.base)
                }
            }
        }
        return nil
    }
    let template = find_template(a)
    let mutable old_lambda_template_level: integer = 0
    if template != nil {
        st.templates = st.templates.appending(template)
        old_lambda_template_level = st.lambda_template_level
        st.lambda_template_level = 0
    }
    // Checking for the enable_if attribute here is what the LLVM
    // demangler does.  This is not very general but perhaps it is
    // sufficient.
    const ENABLE_IF_PREFIX = "Ua9enable_ifI"
    let mutable enable_if_args: [AST] = nil
    if strings::has_prefix(st.str, ENABLE_IF_PREFIX) {
        st.advance(ENABLE_IF_PREFIX.length() - 1)
        enable_if_args = st.template_args()
    }
    let mutable ft = st.bare_function_type(has_return_type(a), explicit_object_parameter)
    let mutable constraint: AST = nil
    if st.str.length() > 0 and st.str[0] == 'Q' {
        constraint = st.constraint_expr()
    }
    if template != nil {
        st.templates = st.templates[..<st.templates.length() - 1]
        st.lambda_template_level = old_lambda_template_level
    }
    ft = simplify(ft)
    if local == FOR_LOCAL_NAME {
        {
            let (mutable functype, ok) = try_as<&FunctionType>(ft)
            if ok {
                functype.for_local_name = true
            }
        }
    }
    if mwq != nil {
        a = mwq.method
        mwq.method = ft
        ft = mwq
    }
    {
        let (mutable q, ok) = try_as<&Qualified>(a)
        if ok and q.local_name {
            let mutable p = &q.name
            {
                let (mutable da, ok) = try_as<&DefaultArg>(*p)
                if ok {
                    p = &da.arg
                }
            }
            {
                let (mutable mwq, ok) = try_as<&MethodWithQualifiers>(*p)
                if ok {
                    *p = mwq.method
                    mwq.method = ft
                    ft = mwq
                }
            }
        }
    }
    let mutable r = (&Typed { name: a, type: ft }) as AST
    if enable_if_args.length() > 0 {
        r = &EnableIf { type: r, args: enable_if_args }
    }
    if constraint != nil {
        r = &Constraint { name: r, requires: constraint }
    }
    return r
}

// has_return_type returns whether the mangled form of a will have a
// return type.
function has_return_type(a: AST) -> boolean {
    when a is {
        &Qualified as a => {
            if a.local_name {
                return has_return_type(a.name)
            }
            return false
        }
        &Template as a => {
            return not is_c_dtor_conversion(a.name)
        }
        &TypeWithQualifiers as a => {
            return has_return_type(a.base)
        }
        &MethodWithQualifiers as a => {
            return has_return_type(a.method)
        }
        _ => {
            return false
        }
    }
}

// is_c_dtor_conversion returns when an AST is a constructor, a
// destructor, or a conversion operator.
function is_c_dtor_conversion(a: AST) -> boolean {
    when a is {
        &Qualified as a => {
            return is_c_dtor_conversion(a.name)
        }
        &Constructor | &Destructor | &Cast => {
            return true
        }
        _ => {
            return false
        }
    }
}

// State.tagged_name parses:
// <tagged-name> ::= <name> B <source-name>
function (mutable st: &State).tagged_name(mutable a: AST) -> AST {
    while st.str.length() > 0 and st.str[0] == 'B' {
        st.advance(1)
        let tag = st.source_name()
        a = &TaggedName { name: a, tag: tag }
    }
    return a
}

// State.name parses:
// <name> ::= <nested-name>
// ::= <unscoped-name>
// ::= <unscoped-template-name> <template-args>
// ::= <local-name>
// <unscoped-name> ::= <unqualified-name>
// ::= St <unqualified-name>
// <unscoped-template-name> ::= <unscoped-name>
// ::= <substitution>
// Besides the name, this returns whether it saw the code indicating
// a C++23 explicit object parameter.
function (mutable st: &State).name() -> (AST, boolean) {
    if st.str.length() < 1 {
        st.fail("expected name")
    }
    let mutable module_val: AST = nil
    when st.str[0] is {
        'N' => {
            return st.nested_name()
        }
        'Z' => {
            return st.local_name()
        }
        'U' => {
            let (a, is_cast) = st.unqualified_name(nil)
            if is_cast {
                st.set_template(a, nil)
            }
            return (a, false)
        }
        'S' => {
            if st.str.length() < 2 {
                st.advance(1)
                st.fail("expected substitution index")
            }
            let mutable a: AST = nil
            let mutable is_cast = false
            let mutable subst = false
            if st.str[1] == 't' {
                st.advance(2)
                (a, is_cast) = st.unqualified_name(nil)
                a = &Qualified { scope: &Name { name: "std" }, name: a, local_name: false }
            } else {
                a = st.substitution(false)
                {
                    let (mn, ok) = try_as<&ModuleName>(a)
                    if ok {
                        module_val = mn
                        break
                    }
                }
                subst = true
            }
            if st.str.length() > 0 and st.str[0] == 'I' {
                if not subst {
                    st.subs.add(a)
                }
                let args = st.template_args()
                let tmpl = &Template { name: a, args: args }
                if is_cast {
                    st.set_template(a, tmpl)
                    st.clear_template_args(args)
                    is_cast = false
                }
                a = tmpl
            }
            if is_cast {
                st.set_template(a, nil)
            }
            return (a, false)
        }
    }
    let (mutable a, mutable is_cast) = st.unqualified_name(module_val)
    if st.str.length() > 0 and st.str[0] == 'I' {
        st.subs.add(a)
        let args = st.template_args()
        let tmpl = &Template { name: a, args: args }
        if is_cast {
            st.set_template(a, tmpl)
            st.clear_template_args(args)
            is_cast = false
        }
        a = tmpl
    }
    if is_cast {
        st.set_template(a, nil)
    }
    return (a, false)
}

// State.nested_name parses:
// <nested-name> ::= N [<CV-qualifiers>] [<ref-qualifier>] <prefix> <unqualified-name> E
// ::= N [<CV-qualifiers>] [<ref-qualifier>] <template-prefix> <template-args> E
// Besides the name, this returns whether it saw the code indicating
// a C++23 explicit object parameter.
function (mutable st: &State).nested_name() -> (AST, boolean) {
    st.check_char('N')
    let mutable q: AST = nil
    let mutable r: string = ""
    let mutable explicit_object_parameter = false
    if st.str.length() > 0 and st.str[0] == 'H' {
        st.advance(1)
        explicit_object_parameter = true
    } else {
        q = st.cv_qualifiers()
        r = st.ref_qualifier()
    }
    let mutable a = st.prefix()
    if q != nil or r != "" {
        a = &MethodWithQualifiers { method: a, qualifiers: q, ref_qualifier: r }
    }
    if st.str.length() == 0 or st.str[0] != 'E' {
        st.fail("expected E after nested name")
    }
    st.advance(1)
    return (a, explicit_object_parameter)
}

// State.prefix parses:
// <prefix> ::= <prefix> <unqualified-name>
// ::= <template-prefix> <template-args>
// ::= <template-param>
// ::= <decltype>
// ::=
// ::= <substitution>
// <template-prefix> ::= <prefix> <(template) unqualified-name>
// ::= <template-param>
// ::= <substitution>
// <decltype> ::= Dt <expression> E
// ::= DT <expression> E
function (mutable st: &State).prefix() -> AST {
    let mutable a: AST = nil
    let mutable last: AST = nil
    let mutable module_val: AST = nil
    let get_last = function(mutable a: AST) -> AST {
        loop {
            {
                let (t, ok) = try_as<&Template>(a)
                if ok {
                    a = t.name
                } else {
                    {
                        let (q, ok) = try_as<&Qualified>(a)
                        if ok {
                            a = q.name
                        } else {
                            {
                                let (t, ok) = try_as<&TaggedName>(a)
                                if ok {
                                    a = t.name
                                } else {
                                    return a
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    let mutable cast: &Cast = nil
    loop {
        if st.str.length() == 0 {
            st.fail("expected prefix")
        }
        let mutable next: AST = nil
        let c = st.str[0]
        if is_digit(c) or is_lower(c) or c == 'U' or c == 'L' or c == 'F' or c == 'W' or (c == 'D' and st.str.length() > 1 and st.str[1] == 'C') {
            let (mutable un, is_un_cast) = st.unqualified_name(module_val)
            next = un
            module_val = nil
            if is_un_cast {
                {
                    let (tn, ok) = try_as<&TaggedName>(un)
                    if ok {
                        un = tn.name
                    }
                }
                cast = assert_as<&Cast>(un)
            }
        } else {
            when st.str[0] is {
                'C' => {
                    let mutable inheriting = false
                    st.advance(1)
                    if st.str.length() > 0 and st.str[0] == 'I' {
                        inheriting = true
                        st.advance(1)
                    }
                    if st.str.length() < 1 {
                        st.fail("expected constructor type")
                    }
                    if last == nil {
                        st.fail("constructor before name is seen")
                    }
                    st.advance(1)
                    let mutable base: AST = nil
                    if inheriting {
                        base = st.demangle_type(false)
                    }
                    next = &Constructor { name: get_last(last), base: base }
                    if st.str.length() > 0 and st.str[0] == 'B' {
                        next = st.tagged_name(next)
                    }
                }
                'D' => {
                    if st.str.length() > 1 and (st.str[1] == 'T' or st.str[1] == 't') {
                        next = st.demangle_type(false)
                    } else {
                        if st.str.length() < 2 {
                            st.fail("expected destructor type")
                        }
                        if last == nil {
                            st.fail("destructor before name is seen")
                        }
                        st.advance(2)
                        next = &Destructor { name: get_last(last) }
                        if st.str.length() > 0 and st.str[0] == 'B' {
                            next = st.tagged_name(next)
                        }
                    }
                }
                'S' => {
                    next = st.substitution(true)
                    {
                        let (mn, ok) = try_as<&ModuleName>(next)
                        if ok {
                            module_val = mn
                            next = nil
                        }
                    }
                }
                'I' => {
                    if a == nil {
                        st.fail("unexpected template arguments")
                    }
                    let mutable args: [AST] = nil
                    args = st.template_args()
                    let tmpl = &Template { name: a, args: args }
                    if cast != nil {
                        st.set_template(cast, tmpl)
                        st.clear_template_args(args)
                        cast = nil
                    }
                    a = nil
                    next = tmpl
                }
                'T' => {
                    next = st.template_param()
                }
                'E' => {
                    if a == nil {
                        st.fail("expected prefix")
                    }
                    if cast != nil {
                        let mutable to_tmpl: &Template = nil
                        {
                            let (cast_templ, ok) = try_as<&Template>(cast.to)
                            if ok {
                                to_tmpl = cast_templ
                            }
                        }
                        st.set_template(cast, to_tmpl)
                    }
                    return a
                }
                'M' => {
                    if a == nil {
                        st.fail("unexpected lambda initializer")
                    }
                    st.advance(1)
                    continue
                }
                'J' => {
                    if a == nil {
                        st.fail("unexpected template arguments")
                    }
                    let mutable args: [AST] = nil
                    while st.str.length() == 0 or st.str[0] != 'E' {
                        let arg = st.template_arg(nil)
                        args = args.appending(arg)
                    }
                    st.advance(1)
                    let tmpl = &Template { name: a, args: args }
                    if cast != nil {
                        st.set_template(cast, tmpl)
                        st.clear_template_args(args)
                        cast = nil
                    }
                    a = nil
                    next = tmpl
                }
                _ => {
                    st.fail("unrecognized letter in prefix")
                }
            }
        }
        if next == nil {
            continue
        }
        last = next
        if a == nil {
            a = next
        } else {
            a = &Qualified { scope: a, name: next, local_name: false }
        }
        if c != 'S' and (st.str.length() == 0 or st.str[0] != 'E') {
            st.subs.add(a)
        }
    }
}

// State.unqualified_name parses:
// <unqualified-name> ::= <operator-name>
// ::= <ctor-dtor-name>
// ::= <source-name>
// ::= <local-source-name>
// <local-source-name>	::= L <source-name> <discriminator>
function (mutable st: &State).unqualified_name(mutable module_val: AST) -> (AST, boolean) {
    let mutable is_cast: boolean = false
    if st.str.length() < 1 {
        st.fail("expected unqualified name")
    }
    module_val = st.module_name(module_val)
    let mutable friend = false
    if st.str.length() > 0 and st.str[0] == 'F' {
        st.advance(1)
        friend = true
        if st.str.length() < 1 {
            st.fail("expected unqualified name")
        }
    }
    let mutable a: AST = nil
    is_cast = false
    let c = st.str[0]
    if is_digit(c) {
        a = st.source_name()
    } else if is_lower(c) {
        (a, _) = st.operator_name(false)
        {
            let (_, ok) = try_as<&Cast>(a)
            if ok {
                is_cast = true
            }
        }
        {
            let (op, ok) = try_as<&Operator>(a)
            if ok and op.name == "operator\"\" " {
                let n = st.source_name()
                a = &Unary { op: op, expr: n, suffix: false, sizeof_type: false }
            }
        }
    } else if c == 'D' and st.str.length() > 1 and st.str[1] == 'C' {
        let mutable bindings: [AST] = nil
        st.advance(2)
        loop {
            let binding = st.source_name()
            bindings = bindings.appending(binding)
            if st.str.length() > 0 and st.str[0] == 'E' {
                st.advance(1)
                break
            }
        }
        a = &StructuredBindings { bindings: bindings }
    } else {
        when c is {
            'C' | 'D' => {
                st.fail("constructor/destructor not in nested name")
            }
            'L' => {
                st.advance(1)
                a = st.source_name()
                a = st.discriminator(a)
            }
            'U' => {
                if st.str.length() < 2 {
                    st.advance(1)
                    st.fail("expected closure or unnamed type")
                }
                let c = st.str[1]
                when c is {
                    'b' => {
                        st.advance(2)
                        st.compact_number()
                        a = &Name { name: "'block-literal'" }
                    }
                    'l' => {
                        a = st.closure_type_name()
                    }
                    't' => {
                        a = st.unnamed_type_name()
                    }
                    _ => {
                        st.advance(1)
                        st.fail("expected closure or unnamed type")
                    }
                }
            }
            _ => {
                st.fail("expected unqualified name")
            }
        }
    }
    if module_val != nil {
        a = &ModuleEntity { module: module_val, name: a }
    }
    if st.str.length() > 0 and st.str[0] == 'B' {
        a = st.tagged_name(a)
    }
    if friend {
        a = &Friend { name: a }
    }
    return (a, is_cast)
}

// State.source_name parses:
// <source-name> ::= <(positive length) number> <identifier>
// identifier ::= <(unqualified source code identifier)>
function (mutable st: &State).source_name() -> AST {
    let val = st.number()
    if val <= 0 {
        st.fail("expected positive number")
    }
    if st.str.length() < val {
        st.fail("not enough characters for identifier")
    }
    let mutable id = st.str[..<val]
    st.advance(val)
    // Look for GCC encoding of anonymous namespace, and make it
    // more friendly.
    const ANON_PREFIX = "_GLOBAL_"
    if strings::has_prefix(id, ANON_PREFIX) and id.length() > ANON_PREFIX.length() + 2 {
        let c1 = id[ANON_PREFIX.length()]
        let c2 = id[ANON_PREFIX.length() + 1]
        if (c1 == '.' or c1 == '_' or c1 == '$') and c2 == 'N' {
            id = "(anonymous namespace)"
        }
    }
    let n = &Name { name: id }
    return n
}

// State.module_name parses:
// <module-name> ::= <module-subname>
// ::= <module-name> <module-subname>
// ::= <substitution>  # passed in by caller
// <module-subname> ::= W <source-name>
// ::= W P <source-name>
// The module name is optional. If it is not present, this returns the parent.
function (mutable st: &State).module_name(parent: AST) -> AST {
    let mutable ret = parent
    while st.str.length() > 0 and st.str[0] == 'W' {
        st.advance(1)
        let mutable is_partition = false
        if st.str.length() > 0 and st.str[0] == 'P' {
            st.advance(1)
            is_partition = true
        }
        let name = st.source_name()
        ret = &ModuleName { parent: ret, name: name, is_partition: is_partition }
        st.subs.add(ret)
    }
    return ret
}

// State.number parses:
// number ::= [n] <(non-negative decimal integer)>
function (mutable st: &State).number() -> integer {
    let mutable neg = false
    if st.str.length() > 0 and st.str[0] == 'n' {
        neg = true
        st.advance(1)
    }
    if st.str.length() == 0 or not is_digit(st.str[0]) {
        st.fail("missing number")
    }
    let mutable val = 0
    while st.str.length() > 0 and is_digit(st.str[0]) {
        if val >= 0x80000000 / 10 - 10 {
            st.fail("numeric overflow")
        }
        val = val * 10 + ((st.str[0] - '0') as integer)
        st.advance(1)
    }
    if neg {
        val = -val
    }
    return val
}

// State.seq_id parses:
// <seq-id> ::= <0-9A-Z>+
// We expect this to be followed by an underscore.
function (mutable st: &State).seq_id(eof_ok: boolean) -> integer {
    if st.str.length() > 0 and st.str[0] == '_' {
        st.advance(1)
        return 0
    }
    let mutable id = 0
    loop {
        if st.str.length() == 0 {
            if eof_ok {
                return id + 1
            }
            st.fail("missing end to sequence ID")
        }
        if id >= 0x80000000 / 36 - 36 {
            st.fail("sequence ID overflow")
        }
        let c = st.str[0]
        if c == '_' {
            st.advance(1)
            return id + 1
        }
        if is_digit(c) {
            id = id * 36 + ((c - '0') as integer)
        } else if is_upper(c) {
            id = id * 36 + ((c - 'A') as integer) + 10
        } else {
            st.fail("invalid character in sequence ID")
        }
        st.advance(1)
    }
}

// An operator is the demangled name, and the number of arguments it
// takes in an expression.
struct Operator_inner {
    name: string,
    args: integer,
    prec: Precedence,
}

// The operators map maps the mangled operator names to information
// about them.
let operators: {string: Operator_inner} = {
    "aN": Operator_inner { name: "&=", args: 2, prec: PREC_ASSIGN },
    "aS": Operator_inner { name: "=", args: 2, prec: PREC_ASSIGN },
    "aa": Operator_inner { name: "&&", args: 2, prec: PREC_LOGICAL_AND },
    "ad": Operator_inner { name: "&", args: 1, prec: PREC_UNARY },
    "an": Operator_inner { name: "&", args: 2, prec: PREC_AND },
    "at": Operator_inner { name: "alignof ", args: 1, prec: PREC_UNARY },
    "aw": Operator_inner { name: "co_await ", args: 1, prec: PREC_PRIMARY },
    "az": Operator_inner { name: "alignof ", args: 1, prec: PREC_UNARY },
    "cc": Operator_inner { name: "const_cast", args: 2, prec: PREC_POSTFIX },
    "cl": Operator_inner { name: "()", args: 2, prec: PREC_POSTFIX },
    "cp": Operator_inner { name: "()", args: 2, prec: PREC_POSTFIX },
    "cm": Operator_inner { name: ",", args: 2, prec: PREC_COMMA },
    "co": Operator_inner { name: "~", args: 1, prec: PREC_UNARY },
    "dV": Operator_inner { name: "/=", args: 2, prec: PREC_ASSIGN },
    "dX": Operator_inner { name: "[...]=", args: 3, prec: PREC_ASSIGN },
    "da": Operator_inner { name: "delete[] ", args: 1, prec: PREC_UNARY },
    "dc": Operator_inner { name: "dynamic_cast", args: 2, prec: PREC_POSTFIX },
    "de": Operator_inner { name: "*", args: 1, prec: PREC_UNARY },
    "di": Operator_inner { name: "=", args: 2, prec: PREC_ASSIGN },
    "dl": Operator_inner { name: "delete ", args: 1, prec: PREC_UNARY },
    "ds": Operator_inner { name: ".*", args: 2, prec: PREC_PTR_MEM },
    "dt": Operator_inner { name: ".", args: 2, prec: PREC_POSTFIX },
    "dv": Operator_inner { name: "/", args: 2, prec: PREC_ASSIGN },
    "dx": Operator_inner { name: "]=", args: 2, prec: PREC_ASSIGN },
    "eO": Operator_inner { name: "^=", args: 2, prec: PREC_ASSIGN },
    "eo": Operator_inner { name: "^", args: 2, prec: PREC_XOR },
    "eq": Operator_inner { name: "==", args: 2, prec: PREC_EQUAL },
    "fl": Operator_inner { name: "...", args: 2, prec: PREC_PRIMARY },
    "fr": Operator_inner { name: "...", args: 2, prec: PREC_PRIMARY },
    "fL": Operator_inner { name: "...", args: 3, prec: PREC_PRIMARY },
    "fR": Operator_inner { name: "...", args: 3, prec: PREC_PRIMARY },
    "ge": Operator_inner { name: ">=", args: 2, prec: PREC_REL },
    "gs": Operator_inner { name: "::", args: 1, prec: PREC_UNARY },
    "gt": Operator_inner { name: ">", args: 2, prec: PREC_REL },
    "ix": Operator_inner { name: "[]", args: 2, prec: PREC_POSTFIX },
    "lS": Operator_inner { name: "<<=", args: 2, prec: PREC_ASSIGN },
    "le": Operator_inner { name: "<=", args: 2, prec: PREC_REL },
    "li": Operator_inner { name: "operator\"\" ", args: 1, prec: PREC_UNARY },
    "ls": Operator_inner { name: "<<", args: 2, prec: PREC_SHIFT },
    "lt": Operator_inner { name: "<", args: 2, prec: PREC_REL },
    "mI": Operator_inner { name: "-=", args: 2, prec: PREC_ASSIGN },
    "mL": Operator_inner { name: "*=", args: 2, prec: PREC_ASSIGN },
    "mi": Operator_inner { name: "-", args: 2, prec: PREC_ADD },
    "ml": Operator_inner { name: "*", args: 2, prec: PREC_MUL },
    "mm": Operator_inner { name: "--", args: 1, prec: PREC_POSTFIX },
    "na": Operator_inner { name: "new[]", args: 3, prec: PREC_UNARY },
    "ne": Operator_inner { name: "!=", args: 2, prec: PREC_EQUAL },
    "ng": Operator_inner { name: "-", args: 1, prec: PREC_UNARY },
    "nt": Operator_inner { name: "!", args: 1, prec: PREC_UNARY },
    "nw": Operator_inner { name: "new", args: 3, prec: PREC_UNARY },
    "nx": Operator_inner { name: "noexcept", args: 1, prec: PREC_UNARY },
    "oR": Operator_inner { name: "|=", args: 2, prec: PREC_ASSIGN },
    "oo": Operator_inner { name: "||", args: 2, prec: PREC_LOGICAL_OR },
    "or": Operator_inner { name: "|", args: 2, prec: PREC_OR },
    "pL": Operator_inner { name: "+=", args: 2, prec: PREC_ASSIGN },
    "pl": Operator_inner { name: "+", args: 2, prec: PREC_ADD },
    "pm": Operator_inner { name: "->*", args: 2, prec: PREC_PTR_MEM },
    "pp": Operator_inner { name: "++", args: 1, prec: PREC_POSTFIX },
    "ps": Operator_inner { name: "+", args: 1, prec: PREC_UNARY },
    "pt": Operator_inner { name: "->", args: 2, prec: PREC_POSTFIX },
    "qu": Operator_inner { name: "?", args: 3, prec: PREC_COND },
    "rM": Operator_inner { name: "%=", args: 2, prec: PREC_ASSIGN },
    "rS": Operator_inner { name: ">>=", args: 2, prec: PREC_ASSIGN },
    "rc": Operator_inner { name: "reinterpret_cast", args: 2, prec: PREC_POSTFIX },
    "rm": Operator_inner { name: "%", args: 2, prec: PREC_MUL },
    "rs": Operator_inner { name: ">>", args: 2, prec: PREC_SHIFT },
    "sP": Operator_inner { name: "sizeof...", args: 1, prec: PREC_UNARY },
    "sZ": Operator_inner { name: "sizeof...", args: 1, prec: PREC_UNARY },
    "sc": Operator_inner { name: "static_cast", args: 2, prec: PREC_POSTFIX },
    "ss": Operator_inner { name: "<=>", args: 2, prec: PREC_SPACESHIP },
    "st": Operator_inner { name: "sizeof ", args: 1, prec: PREC_UNARY },
    "sz": Operator_inner { name: "sizeof ", args: 1, prec: PREC_UNARY },
    "te": Operator_inner { name: "typeid ", args: 1, prec: PREC_POSTFIX },
    "ti": Operator_inner { name: "typeid ", args: 1, prec: PREC_POSTFIX },
    "tr": Operator_inner { name: "throw", args: 0, prec: PREC_PRIMARY },
    "tw": Operator_inner { name: "throw ", args: 1, prec: PREC_UNARY },
}

// State.operator_name parses:
// operator_name ::= many different two character encodings.
// ::= cv <type>
// ::= v <digit> <source-name>
// We need to know whether we are in an expression because it affects
// how we handle template parameters in the type of a cast operator.
function (mutable st: &State).operator_name(in_expression: boolean) -> (AST, integer) {
    if st.str.length() < 2 {
        st.fail("missing operator code")
    }
    let code = st.str[..<2]
    st.advance(2)
    if code[0] == 'v' and is_digit(code[1]) {
        let name = st.source_name()
        return (&Operator { name: (assert_as<&Name>(name)).name }, (code[1] - '0') as integer)
    } else if code == "cv" {
        if not in_expression {
            st.templates = st.templates.appending(nil)
        }
        let t = st.demangle_type(not in_expression)
        if not in_expression {
            st.templates = st.templates[..<st.templates.length() - 1]
        }
        return (&Cast { to: t }, 1)
    } else {
        {
            let (op, ok) = operators[code]
            if ok {
                return (&Operator { name: op.name, precedence: op.prec }, op.args)
            } else {
                st.fail_earlier("unrecognized operator code", 2)
                panic("not reached")
            }
        }
    }
}

// State.local_name parses:
// <local-name> ::= Z <(function) encoding> E <(entity) name> [<discriminator>]
// ::= Z <(function) encoding> E s [<discriminator>]
// ::= Z <(function) encoding> E d [<parameter> number>] _ <entity name>
// Besides the name, this returns whether it saw the code indicating
// a C++23 explicit object parameter.
function (mutable st: &State).local_name() -> (AST, boolean) {
    st.check_char('Z')
    let fn = st.encoding(true, FOR_LOCAL_NAME)
    if st.str.length() == 0 or st.str[0] != 'E' {
        st.fail("expected E after local name")
    }
    st.advance(1)
    if st.str.length() > 0 and st.str[0] == 's' {
        st.advance(1)
        let mutable n: AST = &Name { name: "string literal" }
        n = st.discriminator(n)
        return (&Qualified { scope: fn, name: n, local_name: true }, false)
    } else {
        let mutable num = -1
        if st.str.length() > 0 and st.str[0] == 'd' {
            st.advance(1)
            num = st.compact_number()
        }
        let (mutable n, explicit_object_parameter) = st.name()
        n = st.discriminator(n)
        if num >= 0 {
            n = &DefaultArg { num: num, arg: n }
        }
        return (&Qualified { scope: fn, name: n, local_name: true }, explicit_object_parameter)
    }
}

// Parse a Java resource special-name.
function (mutable st: &State).java_resource() -> AST {
    let off = st.off
    let mutable ln = st.number()
    if ln <= 1 {
        st.fail_earlier("java resource length less than 1", st.off - off)
    }
    if st.str.length() == 0 or st.str[0] != '_' {
        st.fail("expected _ after number")
    }
    st.advance(1)
    ln -= 1
    if st.str.length() < ln {
        st.fail("not enough characters for java resource length")
    }
    let str = st.str[..<ln]
    let mutable final = ""
    st.advance(ln)
    {
        let mutable i = 0
        while i < str.length() {
            if str[i] != '$' {
                final += str[i] as string
            } else {
                if str.length() <= i + 1 {
                    st.fail_earlier("java resource escape at end of string", 1)
                }
                i += 1
                let (r, ok) = ({byte: string}) { 'S': "/", '_': ".", '$': "$" }[str[i]]
                if not ok {
                    st.fail_earlier("unrecognized java resource escape", ln - i - 1)
                }
                final += r
            }
            i += 1
        }
    }
    return &Special { prefix: "java resource ", val: &Name { name: final } }
}

// State.special_name parses:
// <special-name> ::= TV <type>
// ::= TT <type>
// ::= TI <type>
// ::= TS <type>
// ::= TA <template-arg>
// ::= GV <(object) name>
// ::= T <call-offset> <(base) encoding>
// ::= Tc <call-offset> <call-offset> <(base) encoding>
// g++ extensions:
// ::= TC <type> <(offset) number> _ <(base) type>
// ::= TF <type>
// ::= TJ <type>
// ::= GR <name>
// ::= GA <encoding>
// ::= Gr <resource name>
// ::= GTt <encoding>
// ::= GTn <encoding>
// ::= GI <module name>
function (mutable st: &State).special_name() -> AST {
    if st.str[0] == 'T' {
        st.advance(1)
        if st.str.length() == 0 {
            st.fail("expected special name code")
        }
        let c = st.str[0]
        st.advance(1)
        when c is {
            'V' => {
                let t = st.demangle_type(false)
                return &Special { prefix: "vtable for ", val: t }
            }
            'T' => {
                let t = st.demangle_type(false)
                return &Special { prefix: "VTT for ", val: t }
            }
            'I' => {
                let t = st.demangle_type(false)
                return &Special { prefix: "typeinfo for ", val: t }
            }
            'S' => {
                let t = st.demangle_type(false)
                return &Special { prefix: "typeinfo name for ", val: t }
            }
            'A' => {
                let t = st.template_arg(nil)
                return &Special { prefix: "template parameter object for ", val: t }
            }
            'h' => {
                st.call_offset('h')
                let v = st.encoding(true, NOT_FOR_LOCAL_NAME)
                return &Special { prefix: "non-virtual thunk to ", val: v }
            }
            'v' => {
                st.call_offset('v')
                let v = st.encoding(true, NOT_FOR_LOCAL_NAME)
                return &Special { prefix: "virtual thunk to ", val: v }
            }
            'c' => {
                st.call_offset(0)
                st.call_offset(0)
                let v = st.encoding(true, NOT_FOR_LOCAL_NAME)
                return &Special { prefix: "covariant return thunk to ", val: v }
            }
            'C' => {
                let derived = st.demangle_type(false)
                let off = st.off
                let offset = st.number()
                if offset < 0 {
                    st.fail_earlier("expected positive offset", st.off - off)
                }
                if st.str.length() == 0 or st.str[0] != '_' {
                    st.fail("expected _ after number")
                }
                st.advance(1)
                let base = st.demangle_type(false)
                return &Special2 { prefix: "construction vtable for ", val1: base, middle: "-in-", val2: derived }
            }
            'F' => {
                let t = st.demangle_type(false)
                return &Special { prefix: "typeinfo fn for ", val: t }
            }
            'J' => {
                let t = st.demangle_type(false)
                return &Special { prefix: "java Class for ", val: t }
            }
            'H' => {
                let (n, _) = st.name()
                return &Special { prefix: "TLS init function for ", val: n }
            }
            'W' => {
                let (n, _) = st.name()
                return &Special { prefix: "TLS wrapper function for ", val: n }
            }
            _ => {
                st.fail("unrecognized special T name code")
                panic("not reached")
            }
        }
    } else {
        st.check_char('G')
        if st.str.length() == 0 {
            st.fail("expected special name code")
        }
        let c = st.str[0]
        st.advance(1)
        when c is {
            'V' => {
                let (n, _) = st.name()
                return &Special { prefix: "guard variable for ", val: n }
            }
            'R' => {
                let (n, _) = st.name()
                st.seq_id(true)
                return &Special { prefix: "reference temporary for ", val: n }
            }
            'A' => {
                let v = st.encoding(true, NOT_FOR_LOCAL_NAME)
                return &Special { prefix: "hidden alias for ", val: v }
            }
            'T' => {
                if st.str.length() == 0 {
                    st.fail("expected special GT name code")
                }
                let c = st.str[0]
                st.advance(1)
                let v = st.encoding(true, NOT_FOR_LOCAL_NAME)
                when c is {
                    'n' => {
                        return &Special { prefix: "non-transaction clone for ", val: v }
                    }
                    't' => {
                        return &Special { prefix: "transaction clone for ", val: v }
                    }
                    _ => {
                        return &Special { prefix: "transaction clone for ", val: v }
                    }
                }
            }
            'r' => {
                return st.java_resource()
            }
            'I' => {
                let module_val = st.module_name(nil)
                if module_val == nil {
                    st.fail("expected module after GI")
                }
                return &Special { prefix: "initializer for module ", val: module_val }
            }
            _ => {
                st.fail("unrecognized special G name code")
                panic("not reached")
            }
        }
    }
}

// State.call_offset parses:
// <call-offset> ::= h <nv-offset> _
// ::= v <v-offset> _
// <nv-offset> ::= <(offset) number>
// <v-offset> ::= <(offset) number> _ <(virtual offset) number>
// The c parameter, if not 0, is a character we just read which is the
// start of the <call-offset>.
// We don't display the offset information anywhere.
function (mutable st: &State).call_offset(mutable c: byte) {
    if c == 0 {
        if st.str.length() == 0 {
            st.fail("missing call offset")
        }
        c = st.str[0]
        st.advance(1)
    }
    when c is {
        'h' => {
            st.number()
        }
        'v' => {
            st.number()
            if st.str.length() == 0 or st.str[0] != '_' {
                st.fail("expected _ after number")
            }
            st.advance(1)
            st.number()
        }
        _ => {
            st.fail_earlier("unrecognized call offset code", 1)
        }
    }
    if st.str.length() == 0 or st.str[0] != '_' {
        st.fail("expected _ after call offset")
    }
    st.advance(1)
}

// builtin_types maps the type letter to the type name.
let builtin_types: {byte: string} = {
    'a': "signed char",
    'b': "bool",
    'c': "char",
    'd': "double",
    'e': "long double",
    'f': "float",
    'g': "__float128",
    'h': "unsigned char",
    'i': "int",
    'j': "unsigned int",
    'l': "long",
    'm': "unsigned long",
    'n': "__int128",
    'o': "unsigned __int128",
    's': "short",
    't': "unsigned short",
    'v': "void",
    'w': "wchar_t",
    'x': "long long",
    'y': "unsigned long long",
    'z': "...",
}

// State.demangle_type parses:
// <type> ::= <builtin-type>
// ::= <function-type>
// ::= <class-enum-type>
// ::= <array-type>
// ::= <pointer-to-member-type>
// ::= <template-param>
// ::= <template-template-param> <template-args>
// ::= <substitution>
// ::= <CV-qualifiers> <type>
// ::= P <type>
// ::= R <type>
// ::= O <type> (C++0x)
// ::= C <type>
// ::= G <type>
// ::= U <source-name> <type>
// <builtin-type> ::= various one letter codes
// ::= u <source-name>
function (mutable st: &State).demangle_type(is_cast: boolean) -> AST {
    if st.str.length() == 0 {
        st.fail("expected type")
    }
    let mutable add_subst = true
    let mutable q = st.cv_qualifiers()
    if q != nil {
        if st.str.length() == 0 {
            st.fail("expected type")
        }
        if st.str[0] == 'F' {
            add_subst = false
        }
    }
    let mutable ret: AST = nil
    let sub: AST = nil
    {
        let (btype, ok) = builtin_types[st.str[0]]
        if ok {
            ret = &BuiltinType { name: btype }
            st.advance(1)
            if q != nil {
                ret = &TypeWithQualifiers { base: ret, qualifiers: q }
                st.subs.add(ret)
            }
            return ret
        }
    }
    let mutable c = st.str[0]
    when c is {
        'u' => {
            st.advance(1)
            ret = st.source_name()
            if st.str.length() > 0 and st.str[0] == 'I' {
                st.advance(1)
                let base = st.demangle_type(false)
                if st.str.length() == 0 or st.str[0] != 'E' {
                    st.fail("expected E after transformed type")
                }
                st.advance(1)
                ret = &TransformedType { name: (assert_as<&Name>(ret)).name, base: base }
            }
        }
        'F' => {
            ret = st.function_type()
        }
        'N' | 'W' | 'Z' | '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' => {
            (ret, _) = st.name()
        }
        'A' => {
            ret = st.array_type(is_cast)
        }
        'M' => {
            ret = st.pointer_to_member_type(is_cast)
        }
        'T' => {
            if st.str.length() > 1 and (st.str[1] == 's' or st.str[1] == 'u' or st.str[1] == 'e') {
                c = st.str[1]
                st.advance(2)
                (ret, _) = st.name()
                let mutable kind: string = ""
                when c is {
                    's' => {
                        kind = "struct"
                    }
                    'u' => {
                        kind = "union"
                    }
                    'e' => {
                        kind = "enum"
                    }
                }
                ret = &ElaboratedType { kind: kind, type: ret }
                break
            }
            ret = st.template_param()
            if st.str.length() > 0 and st.str[0] == 'I' {
                if not is_cast {
                    st.subs.add(ret)
                    let args = st.template_args()
                    ret = &Template { name: ret, args: args }
                } else {
                    ret = st.demangle_cast_template_args(ret, true)
                }
            }
        }
        'S' => {
            let mutable c2: byte = 0
            if st.str.length() > 1 {
                c2 = st.str[1]
            }
            if is_digit(c2) or c2 == '_' or is_upper(c2) {
                ret = st.substitution(false)
                {
                    let (_, ok) = try_as<&ModuleName>(ret)
                    if ok {
                        (ret, _) = st.unqualified_name(ret)
                        st.subs.add(ret)
                    }
                }
                if st.str.length() == 0 or st.str[0] != 'I' {
                    add_subst = false
                } else {
                    {
                        let (_, ok) = try_as<&TemplateParam>(ret)
                        if not ok or not is_cast {
                            let args = st.template_args()
                            ret = &Template { name: ret, args: args }
                        } else {
                            let next = st.demangle_cast_template_args(ret, false)
                            if next == ret {
                                add_subst = false
                            }
                            ret = next
                        }
                    }
                }
            } else {
                (ret, _) = st.name()
                if ret == sub_ast[c2] or ret == verbose_ast[c2] {
                    add_subst = false
                }
            }
        }
        'O' | 'P' | 'R' | 'C' | 'G' => {
            st.advance(1)
            let t = st.demangle_type(is_cast)
            when c is {
                'O' => {
                    ret = &RvalueReferenceType { base: t }
                }
                'P' => {
                    ret = &PointerType { base: t }
                }
                'R' => {
                    ret = &ReferenceType { base: t }
                }
                'C' => {
                    ret = &ComplexType { base: t }
                }
                'G' => {
                    ret = &ImaginaryType { base: t }
                }
            }
        }
        'U' => {
            if st.str.length() < 2 {
                st.fail("expected source name or unnamed type")
            }
            when st.str[1] is {
                'l' => {
                    ret = st.closure_type_name()
                    add_subst = false
                }
                't' => {
                    ret = st.unnamed_type_name()
                    add_subst = false
                }
                _ => {
                    st.advance(1)
                    let mutable n = st.source_name()
                    if st.str.length() > 0 and st.str[0] == 'I' {
                        let args = st.template_args()
                        n = &Template { name: n, args: args }
                    }
                    let t = st.demangle_type(is_cast)
                    ret = &VendorQualifier { qualifier: n, type: t }
                }
            }
        }
        'D' => {
            st.advance(1)
            if st.str.length() == 0 {
                st.fail("expected D code for type")
            }
            add_subst = false
            let c2 = st.str[0]
            st.advance(1)
            when c2 is {
                'T' | 't' => {
                    ret = st.expression()
                    if st.str.length() == 0 or st.str[0] != 'E' {
                        st.fail("expected E after expression in type")
                    }
                    st.advance(1)
                    ret = &Decltype { expr: ret }
                    add_subst = true
                }
                'p' => {
                    let t = st.demangle_type(is_cast)
                    let pack = st.find_argument_pack(t)
                    ret = &PackExpansion { base: t, pack: pack }
                    add_subst = true
                }
                'a' => {
                    ret = &Name { name: "auto" }
                }
                'c' => {
                    ret = &Name { name: "decltype(auto)" }
                }
                'f' => {
                    ret = &BuiltinType { name: "decimal32" }
                }
                'd' => {
                    ret = &BuiltinType { name: "decimal64" }
                }
                'e' => {
                    ret = &BuiltinType { name: "decimal128" }
                }
                'h' => {
                    ret = &BuiltinType { name: "half" }
                }
                'u' => {
                    ret = &BuiltinType { name: "char8_t" }
                }
                's' => {
                    ret = &BuiltinType { name: "char16_t" }
                }
                'i' => {
                    ret = &BuiltinType { name: "char32_t" }
                }
                'n' => {
                    ret = &BuiltinType { name: "decltype(nullptr)" }
                }
                'F' => {
                    let mutable accum = false
                    let mutable bits = 0
                    if st.str.length() > 0 and is_digit(st.str[0]) {
                        accum = true
                        bits = st.number()
                    }
                    if st.str.length() > 0 and st.str[0] == '_' {
                        if bits == 0 {
                            st.fail("expected non-zero number of bits")
                        }
                        st.advance(1)
                        ret = &BinaryFP { bits: bits }
                    } else {
                        let base = st.demangle_type(is_cast)
                        if st.str.length() > 0 and is_digit(st.str[0]) {
                            st.number()
                        }
                        let mutable sat = false
                        if st.str.length() > 0 {
                            if st.str[0] == 's' {
                                sat = true
                            }
                            st.advance(1)
                        }
                        ret = &FixedType { base: base, accum: accum, sat: sat }
                    }
                }
                'v' => {
                    ret = st.vector_type(is_cast)
                    add_subst = true
                }
                'B' | 'U' => {
                    let signed = c2 == 'B'
                    let mutable size: AST = nil
                    if st.str.length() > 0 and is_digit(st.str[0]) {
                        let bits = st.number()
                        size = &Name { name: fmt::sprintf("%d", bits) }
                    } else {
                        size = st.expression()
                    }
                    if st.str.length() == 0 or st.str[0] != '_' {
                        st.fail("expected _ after _BitInt size")
                    }
                    st.advance(1)
                    ret = &BitIntType { size: size, signed: signed }
                }
                'k' => {
                    let (constraint, _) = st.name()
                    ret = &SuffixType { base: constraint, suffix: "auto" }
                }
                'K' => {
                    let (constraint, _) = st.name()
                    ret = &SuffixType { base: constraint, suffix: "decltype(auto)" }
                }
                _ => {
                    st.fail("unrecognized D code in type")
                }
            }
        }
        _ => {
            st.fail("unrecognized type code")
        }
    }
    if add_subst {
        if sub != nil {
            st.subs.add(sub)
        } else {
            st.subs.add(ret)
        }
    }
    if q != nil {
        {
            let (_, ok) = try_as<&FunctionType>(ret)
            if ok {
                ret = &MethodWithQualifiers { method: ret, qualifiers: q, ref_qualifier: "" }
            } else {
                {
                    let (mutable mwq, ok) = try_as<&MethodWithQualifiers>(ret)
                    if ok {
                        mwq.qualifiers = merge_qualifiers(q, mwq.qualifiers)
                    } else {
                        {
                            let (qsub, ok) = try_as<&TypeWithQualifiers>(ret)
                            if ok {
                                q = merge_qualifiers(q, qsub.qualifiers)
                                ret = qsub.base
                            }
                        }
                        ret = &TypeWithQualifiers { base: ret, qualifiers: q }
                    }
                }
            }
        }
        st.subs.add(ret)
    }
    return ret
}

// State.demangle_cast_template_args is for a rather hideous parse.  When we
// see a template-param followed by a template-args, we need to decide
// whether we have a template-param or a template-template-param.
// Normally it is template-template-param, meaning that we pick up the
// template arguments here.  But, if we are parsing the type for a
// cast operator, then the only way this can be template-template-param
// is if there is another set of template-args immediately after this
// set.  That would look like this:
// <nested-name>
// -> <template-prefix> <template-args>
// -> <prefix> <template-unqualified-name> <template-args>
// -> <unqualified-name> <template-unqualified-name> <template-args>
// -> <source-name> <template-unqualified-name> <template-args>
// -> <source-name> <operator-name> <template-args>
// -> <source-name> cv <type> <template-args>
// -> <source-name> cv <template-template-param> <template-args> <template-args>
// Otherwise, we have this derivation:
// <nested-name>
// -> <template-prefix> <template-args>
// -> <prefix> <template-unqualified-name> <template-args>
// -> <unqualified-name> <template-unqualified-name> <template-args>
// -> <source-name> <template-unqualified-name> <template-args>
// -> <source-name> <operator-name> <template-args>
// -> <source-name> cv <type> <template-args>
// -> <source-name> cv <template-param> <template-args>
// in which the template-args are actually part of the prefix.  For
// the special case where this arises, demangleType is called with
// isCast as true.  This function is then responsible for checking
// whether we see <template-param> <template-args> but there is not
// another following <template-args>.  In that case, we reset the
// parse and just return the <template-param>.
function (mutable st: &State).demangle_cast_template_args(tp: AST, add_subst: boolean) -> AST {
    let save = st.copy()
    let mutable args: [AST] = nil
    let mutable failed = false
    function() {
        defer function() {
            {
                let r = recover()
                if r != nil {
                    {
                        let (_, ok) = try_as<DemangleErr>(r)
                        if ok {
                            failed = true
                        } else {
                            panic(r)
                        }
                    }
                }
            }
        }()
        args = st.template_args()
    }()
    if not failed and st.str.length() > 0 and st.str[0] == 'I' {
        if add_subst {
            st.subs.add(tp)
        }
        return &Template { name: tp, args: args }
    }
    *st = *save
    return tp
}

// merge_qualifiers merges two qualifier lists into one.
function merge_qualifiers(q1_ast: AST, q2_ast: AST) -> AST {
    if q1_ast == nil {
        return q2_ast
    }
    if q2_ast == nil {
        return q1_ast
    }
    let mutable q1 = assert_as<&Qualifiers>(q1_ast)
    let mutable m = ({string: boolean})::new()
    for qual_ast in q1.qualifiers {
        let qual = assert_as<&Qualifier>(qual_ast)
        if qual.exprs.length() == 0 {
            m[qual.name] = true
        }
    }
    let mutable rq = q1.qualifiers
    for qual_ast in (assert_as<&Qualifiers>(q2_ast)).qualifiers {
        let qual = assert_as<&Qualifier>(qual_ast)
        if qual.exprs.length() > 0 {
            rq = rq.appending(qual_ast)
        } else if not m[qual.name] {
            rq = rq.appending(qual_ast)
            m[qual.name] = true
        }
    }
    q1.qualifiers = rq
    return q1
}

// qualifiers maps from the character used in the mangled name to the
// string to print.
let qualifiers: {byte: string} = { 'r': "restrict", 'V': "volatile", 'K': "const" }

// State.cv_qualifiers parses:
// <CV-qualifiers> ::= [r] [V] [K]
function (mutable st: &State).cv_qualifiers() -> AST {
    let mutable q: [AST] = nil
    label 'qual_loop:
    while st.str.length() > 0 {
        {
            let (qv, ok) = qualifiers[st.str[0]]
            if ok {
                let qual = &Qualifier { name: qv }
                q = ([AST]) { qual }.extend(q)
                st.advance(1)
            } else if st.str.length() > 1 and st.str[0] == 'D' {
                let mutable qual: AST = nil
                when st.str[1] is {
                    'x' => {
                        qual = &Qualifier { name: "transaction_safe" }
                        st.advance(2)
                    }
                    'o' => {
                        qual = &Qualifier { name: "noexcept" }
                        st.advance(2)
                    }
                    'O' => {
                        st.advance(2)
                        let expr = st.expression()
                        if st.str.length() == 0 or st.str[0] != 'E' {
                            st.fail("expected E after computed noexcept expression")
                        }
                        st.advance(1)
                        qual = &Qualifier { name: "noexcept", exprs: [expr] }
                    }
                    'w' => {
                        st.advance(2)
                        let parmlist = st.parmlist(false)
                        if st.str.length() == 0 or st.str[0] != 'E' {
                            st.fail("expected E after throw parameter list")
                        }
                        st.advance(1)
                        qual = &Qualifier { name: "throw", exprs: parmlist }
                    }
                    _ => {
                        break 'qual_loop
                    }
                }
                q = ([AST]) { qual }.extend(q)
            } else {
                break
            }
        }
    }
    if q.length() == 0 {
        return nil
    }
    return &Qualifiers { qualifiers: q }
}

// State.ref_qualifier parses:
// <ref-qualifier> ::= R
// ::= O
function (mutable st: &State).ref_qualifier() -> string {
    if st.str.length() > 0 {
        when st.str[0] is {
            'R' => {
                st.advance(1)
                return "&"
            }
            'O' => {
                st.advance(1)
                return "&&"
            }
        }
    }
    return ""
}

// State.parmlist parses:
// <type>+
function (mutable st: &State).parmlist(explicit_object_parameter: boolean) -> [AST] {
    let mutable ret: [AST] = nil
    loop {
        if st.str.length() < 1 {
            break
        }
        if st.str[0] == 'E' or st.str[0] == '.' {
            break
        }
        if (st.str[0] == 'R' or st.str[0] == 'O') and st.str.length() > 1 and st.str[1] == 'E' {
            break
        }
        if st.str[0] == 'Q' {
            break
        }
        let mutable ptype = st.demangle_type(false)
        if ret.length() == 0 and explicit_object_parameter {
            ptype = &ExplicitObjectParameter { base: ptype }
        }
        ret = ret.appending(ptype)
    }
    if ret.length() == 0 {
        st.fail("expected at least one type in type list")
    }
    if ret.length() == 1 {
        {
            let (bt, ok) = try_as<&BuiltinType>(ret[0])
            if ok and bt.name == "void" {
                ret = nil
            }
        }
    }
    return ret
}

// State.function_type parses:
// <function-type> ::= F [Y] <bare-function-type> [<ref-qualifier>] E
function (mutable st: &State).function_type() -> AST {
    st.check_char('F')
    if st.str.length() > 0 and st.str[0] == 'Y' {
        st.advance(1)
    }
    let mutable ret = st.bare_function_type(true, false)
    let r = st.ref_qualifier()
    if r != "" {
        ret = &MethodWithQualifiers { method: ret, qualifiers: nil, ref_qualifier: r }
    }
    if st.str.length() == 0 or st.str[0] != 'E' {
        st.fail("expected E after function type")
    }
    st.advance(1)
    return ret
}

// State.bare_function_type parses:
// <bare-function-type> ::= [J]<type>+
function (mutable st: &State).bare_function_type(mutable has_return_type: boolean, explicit_object_parameter: boolean) -> AST {
    if st.str.length() > 0 and st.str[0] == 'J' {
        has_return_type = true
        st.advance(1)
    }
    let mutable return_type: AST = nil
    if has_return_type {
        return_type = st.demangle_type(false)
    }
    let types = st.parmlist(explicit_object_parameter)
    return &FunctionType { return: return_type, args: types, for_local_name: false }
}

// State.array_type parses:
// <array-type> ::= A <(positive dimension) number> _ <(element) type>
// ::= A [<(dimension) expression>] _ <(element) type>
function (mutable st: &State).array_type(is_cast: boolean) -> AST {
    st.check_char('A')
    if st.str.length() == 0 {
        st.fail("missing array dimension")
    }
    let mutable dim: AST = nil
    if st.str[0] == '_' {
        dim = &Name { name: "" }
    } else if is_digit(st.str[0]) {
        let mutable i = 1
        while st.str.length() > i and is_digit(st.str[i]) {
            i += 1
        }
        dim = &Name { name: st.str[..<i] }
        st.advance(i)
    } else {
        dim = st.expression()
    }
    if st.str.length() == 0 or st.str[0] != '_' {
        st.fail("expected _ after dimension")
    }
    st.advance(1)
    let t = st.demangle_type(is_cast)
    let arr = &ArrayType { dimension: dim, element: t }
    {
        let (q, ok) = try_as<&TypeWithQualifiers>(arr.element)
        if ok {
            return &TypeWithQualifiers { base: &ArrayType { dimension: dim, element: q.base }, qualifiers: q.qualifiers }
        }
    }
    return arr
}

// State.vector_type parses:
// <vector-type> ::= Dv <number> _ <type>
// ::= Dv _ <expression> _ <type>
function (mutable st: &State).vector_type(is_cast: boolean) -> AST {
    if st.str.length() == 0 {
        st.fail("expected vector dimension")
    }
    let mutable dim: AST = nil
    if st.str[0] == '_' {
        st.advance(1)
        dim = st.expression()
    } else {
        let num = st.number()
        dim = &Name { name: fmt::sprintf("%d", num) }
    }
    if st.str.length() == 0 or st.str[0] != '_' {
        st.fail("expected _ after vector dimension")
    }
    st.advance(1)
    let t = st.demangle_type(is_cast)
    return &VectorType { dimension: dim, base: t }
}

// State.pointer_to_member_type parses:
// <pointer-to-member-type> ::= M <(class) type> <(member) type>
function (mutable st: &State).pointer_to_member_type(is_cast: boolean) -> AST {
    st.check_char('M')
    let cl = st.demangle_type(false)
    let mem = st.demangle_type(is_cast)
    return &PtrMem { class: cl, member: mem }
}

// State.compact_number parses:
// <non-negative number> _
function (mutable st: &State).compact_number() -> integer {
    if st.str.length() == 0 {
        st.fail("missing index")
    }
    if st.str[0] == '_' {
        st.advance(1)
        return 0
    } else if st.str[0] == 'n' {
        st.fail("unexpected negative number")
    }
    let n = st.number()
    if st.str.length() == 0 or st.str[0] != '_' {
        st.fail("missing underscore after number")
    }
    st.advance(1)
    return n + 1
}

// State.template_param parses:
// <template-param> ::= T_
// ::= T <(parameter-2 non-negative) number> _
// ::= TL <level-1> __
// ::= TL <level-1> _ <parameter-2 non-negative number> _
// When a template parameter is a substitution candidate, any
// reference to that substitution refers to the template parameter
// with the same index in the currently active template, not to
// whatever the template parameter would be expanded to here.  We sort
// this out in substitution and simplify.
function (mutable st: &State).template_param() -> AST {
    let off = st.off
    let str = st.str
    st.check_char('T')
    let mutable level = 0
    if st.str.length() > 0 and st.str[0] == 'L' {
        st.advance(1)
        level = st.compact_number()
    }
    let n = st.compact_number()
    if st.parsing_constraint {
        return &Name { name: str[..<st.off - 1 - off] }
    }
    if level >= st.templates.length() {
        if st.lambda_template_level > 0 and level == st.lambda_template_level - 1 {
            return &LambdaAuto { index: n }
        }
        st.fail_earlier(fmt::sprintf("template parameter is not in scope of template (level %d >= %d)", level, st.templates.length()), st.off - off)
    }
    let template = st.templates[level]
    if template == nil {
        return &TemplateParam { index: n, template: nil }
    }
    if n >= template.args.length() {
        if st.lambda_template_level > 0 and level == st.lambda_template_level - 1 {
            return &LambdaAuto { index: n }
        }
        st.fail_earlier(fmt::sprintf("template index out of range (%d >= %d)", n, template.args.length()), st.off - off)
    }
    return &TemplateParam { index: n, template: template }
}

// State.set_template sets the Template field of any TemplateParam's in a.
// This handles the forward referencing template parameters found in
// cast operators.
function (mutable st: &State).set_template(a: AST, tmpl: &Template) {
    let mutable seen = ({AST: boolean})::new()
    a.traverse(function(a: AST) -> boolean {
        {
            let a = a
            when a is {
                &TemplateParam as a => {
                    if a.template != nil {
                        if tmpl != nil {
                            st.fail("duplicate template parameters")
                        }
                        return false
                    }
                    if tmpl == nil {
                        st.fail("cast template parameter not in scope of template")
                    }
                    if a.index >= tmpl.args.length() {
                        st.fail(fmt::sprintf("cast template index out of range (%d >= %d)", a.index, tmpl.args.length()))
                    }
                    a.template = tmpl
                    return false
                }
                &Closure => {
                    return false
                }
                _ => {
                    if seen[a] {
                        return false
                    }
                    seen[a] = true
                    return true
                }
            }
        }
    })
}

// State.clear_template_args gives an error for any unset Template field in
// args.  This handles erroneous cases where a cast operator with a
// forward referenced template is in the scope of another cast
// operator.
function (mutable st: &State).clear_template_args(args: [AST]) {
    for a in args {
        st.set_template(a, nil)
    }
}

// State.template_args parses:
// <template-args> ::= I <template-arg>+ E
function (mutable st: &State).template_args() -> [AST] {
    if st.str.length() == 0 or (st.str[0] != 'I' and st.str[0] != 'J') {
        panic("internal error")
    }
    st.advance(1)
    let mutable ret: [AST] = nil
    while st.str.length() == 0 or st.str[0] != 'E' {
        let arg = st.template_arg(ret)
        ret = ret.appending(arg)
        if st.str.length() > 0 and st.str[0] == 'Q' {
            st.constraint_expr()
            if st.str.length() == 0 or st.str[0] != 'E' {
                st.fail("expected end of template arguments after constraint")
            }
        }
    }
    st.advance(1)
    return ret
}

// State.template_arg parses:
// <template-arg> ::= <type>
// ::= X <expression> E
// ::= <expr-primary>
// ::= J <template-arg>* E
// ::= LZ <encoding> E
// ::= <template-param-decl> <template-arg>
function (mutable st: &State).template_arg(prev: [AST]) -> AST {
    if st.str.length() == 0 {
        st.fail("missing template argument")
    }
    when st.str[0] is {
        'X' => {
            st.advance(1)
            let expr = st.expression()
            if st.str.length() == 0 or st.str[0] != 'E' {
                st.fail("missing end of expression")
            }
            st.advance(1)
            return expr
        }
        'L' => {
            return st.expr_primary()
        }
        'I' | 'J' => {
            let args = st.template_args()
            return &ArgumentPack { args: args }
        }
        'T' => {
            let mutable arg: byte = 0
            if st.str.length() > 1 {
                arg = st.str[1]
            }
            when arg is {
                'y' | 'n' | 't' | 'p' | 'k' => {
                    let off = st.off
                    let template = &Template { args: prev }
                    st.templates = st.templates.appending(template)
                    let (param, _) = st.template_param_decl()
                    st.templates = st.templates[..<st.templates.length() - 1]
                    if param == nil {
                        st.fail_earlier("expected template parameter as template argument", st.off - off)
                    }
                    let arg = st.template_arg(nil)
                    return &TemplateParamQualifiedArg { param: param, arg: arg }
                }
            }
            return st.demangle_type(false)
        }
        _ => {
            return st.demangle_type(false)
        }
    }
}

// State.expr_list parses a sequence of expressions up to a terminating character.
function (mutable st: &State).expr_list(stop: byte) -> AST {
    if st.str.length() > 0 and st.str[0] == stop {
        st.advance(1)
        return &ExprList { exprs: nil }
    }
    let mutable exprs: [AST] = nil
    loop {
        let e = st.expression()
        exprs = exprs.appending(e)
        if st.str.length() > 0 and st.str[0] == stop {
            st.advance(1)
            break
        }
    }
    return &ExprList { exprs: exprs }
}

// State.expression parses:
// <expression> ::= <(unary) operator-name> <expression>
// ::= <(binary) operator-name> <expression> <expression>
// ::= <(trinary) operator-name> <expression> <expression> <expression>
// ::= pp_ <expression>
// ::= mm_ <expression>
// ::= cl <expression>+ E
// ::= cl <expression>+ E
// ::= cv <type> <expression>
// ::= cv <type> _ <expression>* E
// ::= tl <type> <braced-expression>* E
// ::= il <braced-expression>* E
// ::= [gs] nw <expression>* _ <type> E
// ::= [gs] nw <expression>* _ <type> <initializer>
// ::= [gs] na <expression>* _ <type> E
// ::= [gs] na <expression>* _ <type> <initializer>
// ::= [gs] dl <expression>
// ::= [gs] da <expression>
// ::= dc <type> <expression>
// ::= sc <type> <expression>
// ::= cc <type> <expression>
// ::= mc <parameter type> <expr> [<offset number>] E
// ::= rc <type> <expression>
// ::= ti <type>
// ::= te <expression>
// ::= so <referent type> <expr> [<offset number>] <union-selector>* [p] E
// ::= st <type>
// ::= sz <expression>
// ::= at <type>
// ::= az <expression>
// ::= nx <expression>
// ::= <template-param>
// ::= <function-param>
// ::= dt <expression> <unresolved-name>
// ::= pt <expression> <unresolved-name>
// ::= ds <expression> <expression>
// ::= sZ <template-param>
// ::= sZ <function-param>
// ::= sP <template-arg>* E
// ::= sp <expression>
// ::= fl <binary operator-name> <expression>
// ::= fr <binary operator-name> <expression>
// ::= fL <binary operator-name> <expression> <expression>
// ::= fR <binary operator-name> <expression> <expression>
// ::= tw <expression>
// ::= tr
// ::= u <source-name> <template-arg>* E
// ::= <unresolved-name>
// ::= <expr-primary>
// <function-param> ::= fp <CV-qualifiers> _
// ::= fp <CV-qualifiers> <number>
// ::= fL <number> p <CV-qualifiers> _
// ::= fL <number> p <CV-qualifiers> <number>
// ::= fpT
// <braced-expression> ::= <expression>
// ::= di <field source-name> <braced-expression>
// ::= dx <index expression> <braced-expression>
// ::= dX <range begin expression> <range end expression> <braced-expression>
function (mutable st: &State).expression() -> AST {
    if st.str.length() == 0 {
        st.fail("expected expression")
    }
    if st.str[0] == 'L' {
        return st.expr_primary()
    } else if st.str[0] == 'T' {
        return st.template_param()
    } else if st.str[0] == 's' and st.str.length() > 1 and st.str[1] == 'o' {
        st.advance(2)
        return st.subobject()
    } else if st.str[0] == 's' and st.str.length() > 1 and st.str[1] == 'r' {
        return st.unresolved_name()
    } else if st.str[0] == 's' and st.str.length() > 1 and st.str[1] == 'p' {
        st.advance(2)
        let e = st.expression()
        let pack = st.find_argument_pack(e)
        return &PackExpansion { base: e, pack: pack }
    } else if st.str[0] == 's' and st.str.length() > 1 and st.str[1] == 'Z' {
        st.advance(2)
        let off = st.off
        let e = st.expression()
        let ap = st.find_argument_pack(e)
        if ap == nil {
            st.fail_earlier("missing argument pack", st.off - off)
        }
        return &SizeofPack { pack: ap }
    } else if st.str[0] == 's' and st.str.length() > 1 and st.str[1] == 'P' {
        st.advance(2)
        let mutable args: [AST] = nil
        while st.str.length() == 0 or st.str[0] != 'E' {
            let arg = st.template_arg(nil)
            args = args.appending(arg)
        }
        st.advance(1)
        return &SizeofArgs { args: args }
    } else if st.str[0] == 'f' and st.str.length() > 1 and st.str[1] == 'p' {
        st.advance(2)
        if st.str.length() > 0 and st.str[0] == 'T' {
            st.advance(1)
            return &FunctionParam { index: 0 }
        } else {
            st.cv_qualifiers()
            let index = st.compact_number()
            return &FunctionParam { index: index + 1 }
        }
    } else if st.str[0] == 'f' and st.str.length() > 2 and st.str[1] == 'L' and is_digit(st.str[2]) {
        st.advance(2)
        st.number()
        if st.str.length() == 0 or st.str[0] != 'p' {
            st.fail("expected p after function parameter scope count")
        }
        st.advance(1)
        st.cv_qualifiers()
        let index = st.compact_number()
        return &FunctionParam { index: index + 1 }
    } else if st.str[0] == 'm' and st.str.length() > 1 and st.str[1] == 'c' {
        st.advance(2)
        let typ = st.demangle_type(false)
        let expr = st.expression()
        let mutable offset = 0
        if st.str.length() > 0 and (st.str[0] == 'n' or is_digit(st.str[0])) {
            offset = st.number()
        }
        if st.str.length() == 0 or st.str[0] != 'E' {
            st.fail("expected E after pointer-to-member conversion")
        }
        st.advance(1)
        return &PtrMemCast { type: typ, expr: expr, offset: offset }
    } else if is_digit(st.str[0]) or (st.str[0] == 'o' and st.str.length() > 1 and st.str[1] == 'n') {
        if st.str[0] == 'o' {
            st.advance(2)
        }
        let (mutable n, _) = st.unqualified_name(nil)
        if st.str.length() > 0 and st.str[0] == 'I' {
            let args = st.template_args()
            n = &Template { name: n, args: args }
        }
        return n
    } else if (st.str[0] == 'i' or st.str[0] == 't') and st.str.length() > 1 and st.str[1] == 'l' {
        let c = st.str[0]
        st.advance(2)
        let mutable t: AST = nil
        if c == 't' {
            t = st.demangle_type(false)
        }
        let exprs = st.expr_list('E')
        return &InitializerList { type: t, exprs: exprs }
    } else if st.str[0] == 's' and st.str.length() > 1 and st.str[1] == 't' {
        let (o, _) = st.operator_name(true)
        let t = st.demangle_type(false)
        return &Unary { op: o, expr: t, suffix: false, sizeof_type: true }
    } else if st.str[0] == 'u' {
        st.advance(1)
        let name = st.source_name()
        {
            let (n, ok) = try_as<&Name>(name)
            if ok and n.name == "__uuidof" {
                if st.str.length() < 2 {
                    st.fail("missing uuidof argument")
                }
                let mutable operand: AST = nil
                if st.str[0] == 't' {
                    st.advance(1)
                    operand = st.demangle_type(false)
                } else if st.str[0] == 'z' {
                    st.advance(1)
                    operand = st.expression()
                }
                if operand != nil {
                    return &Binary { op: &Operator { name: "()" }, left: name, right: &ExprList { exprs: [operand] } }
                }
            }
        }
        let mutable args: [AST] = nil
        loop {
            if st.str.length() == 0 {
                st.fail("missing argument in vendor extended expressoin")
            }
            if st.str[0] == 'E' {
                st.advance(1)
                break
            }
            let arg = st.template_arg(nil)
            args = args.appending(arg)
        }
        return &Binary { op: &Operator { name: "()" }, left: name, right: &ExprList { exprs: args } }
    } else if st.str[0] == 'r' and st.str.length() > 1 and (st.str[1] == 'q' or st.str[1] == 'Q') {
        return st.requires_expr()
    } else {
        if st.str.length() < 2 {
            st.fail("missing operator code")
        }
        let code = st.str[..<2]
        let (o, args) = st.operator_name(true)
        when args is {
            0 => {
                return &Nullary { op: o }
            }
            1 => {
                let mutable suffix = false
                if code == "pp" or code == "mm" {
                    if st.str.length() > 0 and st.str[0] == '_' {
                        st.advance(1)
                    } else {
                        suffix = true
                    }
                }
                let mutable operand: AST = nil
                {
                    let (_, ok) = try_as<&Cast>(o)
                    if ok and st.str.length() > 0 and st.str[0] == '_' {
                        st.advance(1)
                        operand = st.expr_list('E')
                    } else {
                        operand = st.expression()
                    }
                }
                return &Unary { op: o, expr: operand, suffix: suffix, sizeof_type: false }
            }
            2 => {
                let mutable left: AST = nil
                let mutable right: AST = nil
                if code == "sc" or code == "dc" or code == "cc" or code == "rc" {
                    left = st.demangle_type(false)
                } else if code[0] == 'f' {
                    (left, _) = st.operator_name(true)
                    right = st.expression()
                    return &Fold { left: code[1] == 'l', op: left, arg1: right, arg2: nil }
                } else if code == "di" {
                    (left, _) = st.unqualified_name(nil)
                } else {
                    left = st.expression()
                }
                if code == "cl" or code == "cp" {
                    right = st.expr_list('E')
                } else if code == "dt" or code == "pt" {
                    if st.str.length() > 0 and st.str[0] == 'L' {
                        right = st.expr_primary()
                    } else {
                        right = st.unresolved_name()
                        if st.str.length() > 0 and st.str[0] == 'I' {
                            let args = st.template_args()
                            right = &Template { name: right, args: args }
                        }
                    }
                } else {
                    right = st.expression()
                }
                return &Binary { op: o, left: left, right: right }
            }
            3 => {
                if code[0] == 'n' {
                    if code[1] != 'w' and code[1] != 'a' {
                        panic("internal error")
                    }
                    let mutable place = st.expr_list('_')
                    if (assert_as<&ExprList>(place)).exprs == nil {
                        place = nil
                    }
                    let t = st.demangle_type(false)
                    let mutable ini: AST = nil
                    if st.str.length() > 0 and st.str[0] == 'E' {
                        st.advance(1)
                    } else if st.str.length() > 1 and st.str[0] == 'p' and st.str[1] == 'i' {
                        st.advance(2)
                        ini = st.expr_list('E')
                    } else if st.str.length() > 1 and st.str[0] == 'i' and st.str[1] == 'l' {
                        ini = st.expression()
                    } else {
                        st.fail("unrecognized new initializer")
                    }
                    return &New { op: o, place: place, type: t, init: ini }
                } else if code[0] == 'f' {
                    let (first, _) = st.operator_name(true)
                    let second = st.expression()
                    let third = st.expression()
                    return &Fold { left: code[1] == 'L', op: first, arg1: second, arg2: third }
                } else {
                    let first = st.expression()
                    let second = st.expression()
                    let third = st.expression()
                    return &Trinary { op: o, first: first, second: second, third: third }
                }
            }
            _ => {
                st.fail(fmt::sprintf("unsupported number of operator arguments: %d", args))
                panic("not reached")
            }
        }
    }
}

// State.subobject parses:
// <expression> ::= so <referent type> <expr> [<offset number>] <union-selector>* [p] E
// <union-selector> ::= _ [<number>]
function (mutable st: &State).subobject() -> AST {
    let typ = st.demangle_type(false)
    let expr = st.expression()
    let mutable offset = 0
    if st.str.length() > 0 and (st.str[0] == 'n' or is_digit(st.str[0])) {
        offset = st.number()
    }
    let mutable selectors: [integer] = nil
    while st.str.length() > 0 and st.str[0] == '_' {
        st.advance(1)
        let mutable selector = 0
        if st.str.length() > 0 and (st.str[0] == 'n' or is_digit(st.str[0])) {
            selector = st.number()
        }
        selectors = selectors.appending(selector)
    }
    let mutable past_end = false
    if st.str.length() > 0 and st.str[0] == 'p' {
        st.advance(1)
        past_end = true
    }
    if st.str.length() == 0 or st.str[0] != 'E' {
        st.fail("expected E after subobject")
    }
    st.advance(1)
    return &Subobject { type: typ, sub_expr: expr, offset: offset, selectors: selectors, past_end: past_end }
}

// State.unresolved_name parses:
// <unresolved-name> ::= [gs] <base-unresolved-name>
// ::= sr <unresolved-type> <base-unresolved-name>
// ::= srN <unresolved-type> <unresolved-qualifier-level>+ E <base-unresolved-name>
// ::= [gs] sr <unresolved-qualifier-level>+ E <base-unresolved-name>
function (mutable st: &State).unresolved_name() -> AST {
    if st.str.length() >= 2 and st.str[..<2] == "gs" {
        st.advance(2)
        let n = st.unresolved_name()
        return &Unary { op: &Operator { name: "::" }, expr: n, suffix: false, sizeof_type: false }
    } else if st.str.length() >= 2 and st.str[..<2] == "sr" {
        st.advance(2)
        if st.str.length() == 0 {
            st.fail("expected unresolved type")
        }
        when st.str[0] is {
            'T' | 'D' | 'S' => {
                let t = st.demangle_type(false)
                let mutable n = st.base_unresolved_name()
                n = &Qualified { scope: t, name: n, local_name: false }
                if st.str.length() > 0 and st.str[0] == 'I' {
                    let args = st.template_args()
                    n = &Template { name: n, args: args }
                    st.subs.add(n)
                }
                return n
            }
            _ => {
                let mutable s: AST = nil
                if st.str[0] == 'N' {
                    st.advance(1)
                    s = st.demangle_type(false)
                }
                while st.str.length() == 0 or st.str[0] != 'E' {
                    if s != nil and st.str.length() > 0 and not is_digit(st.str[0]) {
                        {
                            let (q, ok) = try_as<&Qualified>(s)
                            if ok {
                                let a = q.scope
                                {
                                    let (t, ok) = try_as<&Template>(a)
                                    if ok {
                                        st.subs.add(t.name)
                                        st.subs.add(t)
                                    } else {
                                        st.subs.add(a)
                                    }
                                }
                                return s
                            }
                        }
                    }
                    let mutable n = st.source_name()
                    if st.str.length() > 0 and st.str[0] == 'I' {
                        st.subs.add(n)
                        let args = st.template_args()
                        n = &Template { name: n, args: args }
                    }
                    if s == nil {
                        s = n
                    } else {
                        s = &Qualified { scope: s, name: n, local_name: false }
                    }
                }
                if s == nil {
                    st.fail("missing scope in unresolved name")
                }
                st.advance(1)
                let n = st.base_unresolved_name()
                return &Qualified { scope: s, name: n, local_name: false }
            }
        }
    } else {
        return st.base_unresolved_name()
    }
}

// State.base_unresolved_name parses:
// <base-unresolved-name> ::= <simple-id>
// ::= on <operator-name>
// ::= on <operator-name> <template-args>
// ::= dn <destructor-name>
// <simple-id> ::= <source-name> [ <template-args> ]
function (mutable st: &State).base_unresolved_name() -> AST {
    let mutable n: AST = nil
    if st.str.length() >= 2 and st.str[..<2] == "on" {
        st.advance(2)
        (n, _) = st.operator_name(true)
    } else if st.str.length() >= 2 and st.str[..<2] == "dn" {
        st.advance(2)
        if st.str.length() > 0 and is_digit(st.str[0]) {
            n = st.source_name()
        } else {
            n = st.demangle_type(false)
        }
        n = &Destructor { name: n }
    } else if st.str.length() > 0 and is_digit(st.str[0]) {
        n = st.source_name()
    } else {
        (n, _) = st.operator_name(true)
    }
    if st.str.length() > 0 and st.str[0] == 'I' {
        let args = st.template_args()
        n = &Template { name: n, args: args }
    }
    return n
}

// State.requires_expr parses:
// <expression> ::= rQ <bare-function-type> _ <requirement>+ E
// ::= rq <requirement>+ E
// <requirement> ::= X <expression> [N] [R <type-constraint>]
// ::= T <type>
// ::= Q <constraint-expression>
function (mutable st: &State).requires_expr() -> AST {
    st.check_char('r')
    if st.str.length() == 0 or (st.str[0] != 'q' and st.str[0] != 'Q') {
        st.fail("expected q or Q in requires clause in expression")
    }
    let kind = st.str[0]
    st.advance(1)
    let mutable params: [AST] = nil
    if kind == 'Q' {
        while st.str.length() > 0 and st.str[0] != '_' {
            let typ = st.demangle_type(false)
            params = params.appending(typ)
        }
        st.advance(1)
    }
    let mutable requirements: [AST] = nil
    while st.str.length() > 0 and st.str[0] != 'E' {
        let mutable req: AST = nil
        when st.str[0] is {
            'X' => {
                st.advance(1)
                let expr = st.expression()
                let mutable noexcept: boolean = false
                if st.str.length() > 0 and st.str[0] == 'N' {
                    st.advance(1)
                    noexcept = true
                }
                let mutable type_req: AST = nil
                if st.str.length() > 0 and st.str[0] == 'R' {
                    st.advance(1)
                    (type_req, _) = st.name()
                }
                req = &ExprRequirement { expr: expr, noexcept: noexcept, type_req: type_req }
            }
            'T' => {
                st.advance(1)
                let typ = st.demangle_type(false)
                req = &TypeRequirement { type: typ }
            }
            'Q' => {
                st.advance(1)
                let expr = st.expression()
                req = &NestedRequirement { constraint: expr }
            }
            _ => {
                st.fail("unrecognized requirement code")
            }
        }
        requirements = requirements.appending(req)
    }
    if st.str.length() == 0 or st.str[0] != 'E' {
        st.fail("expected E after requirements")
    }
    st.advance(1)
    return &RequiresExpr { params: params, requirements: requirements }
}

// State.expr_primary parses:
// <expr-primary> ::= L <type> <(value) number> E
// ::= L <type> <(value) float> E
// ::= L <mangled-name> E
function (mutable st: &State).expr_primary() -> AST {
    st.check_char('L')
    if st.str.length() == 0 {
        st.fail("expected primary expression")
    }
    let mutable ret: AST = nil
    if st.str[0] == '_' or st.str[0] == 'Z' {
        if st.str[0] == '_' {
            st.advance(1)
        }
        if st.str.length() == 0 or st.str[0] != 'Z' {
            st.fail("expected mangled name")
        }
        st.advance(1)
        ret = st.encoding(true, NOT_FOR_LOCAL_NAME)
    } else {
        let t = st.demangle_type(false)
        let is_array_type = function(mutable typ: AST) -> boolean {
            {
                let (twq, ok) = try_as<&TypeWithQualifiers>(typ)
                if ok {
                    typ = twq.base
                }
            }
            let (_, ok) = try_as<&ArrayType>(typ)
            return ok
        }
        let mutable neg = false
        if st.str.length() > 0 and st.str[0] == 'n' {
            neg = true
            st.advance(1)
        }
        if st.str.length() > 0 and st.str[0] == 'E' {
            {
                let (bt, ok) = try_as<&BuiltinType>(t)
                if ok and bt.name == "decltype(nullptr)" {
                } else {
                    {
                        let (cl, ok) = try_as<&Closure>(t)
                        if ok {
                            st.advance(1)
                            return &LambdaExpr { type: cl }
                        } else if is_array_type(t) {
                            st.advance(1)
                            return &StringLiteral { type: t }
                        } else {
                            st.fail("missing literal value")
                        }
                    }
                }
            }
        }
        let mutable i = 0
        while st.str.length() > i and st.str[i] != 'E' {
            i += 1
        }
        let val = st.str[..<i]
        st.advance(i)
        ret = &Literal { type: t, val: val, neg: neg }
    }
    if st.str.length() == 0 or st.str[0] != 'E' {
        st.fail("expected E after literal")
    }
    st.advance(1)
    return ret
}

// State.discriminator parses:
// <discriminator> ::= _ <(non-negative) number> (when number < 10)
// __ <(non-negative) number> _ (when number >= 10)
function (mutable st: &State).discriminator(a: AST) -> AST {
    if st.str.length() == 0 or st.str[0] != '_' {
        {
            let mutable i = 0
            while i < st.str.length() {
                if not is_digit(st.str[i]) {
                    return a
                }
                i += 1
            }
        }
        st.advance(st.str.length())
        return a
    }
    let off = st.off
    st.advance(1)
    let mutable trailing_underscore = false
    if st.str.length() > 0 and st.str[0] == '_' {
        st.advance(1)
        trailing_underscore = true
    }
    let d = st.number()
    if d < 0 {
        st.fail_earlier("invalid negative discriminator", st.off - off)
    }
    if trailing_underscore and d >= 10 {
        if st.str.length() == 0 or st.str[0] != '_' {
            st.fail("expected _ after discriminator >= 10")
        }
        st.advance(1)
    }
    return a
}

// State.closure_type_name parses:
// <closure-type-name> ::= Ul <lambda-sig> E [ <nonnegative number> ] _
// <lambda-sig> ::= <parameter type>+
function (mutable st: &State).closure_type_name() -> AST {
    st.check_char('U')
    st.check_char('l')
    let old_lambda_template_level = st.lambda_template_level
    st.lambda_template_level = st.templates.length() + 1
    let mutable template_args: [AST] = nil
    let mutable template: &Template = nil
    while st.str.length() > 1 and st.str[0] == 'T' {
        let (arg, template_val) = st.template_param_decl()
        if arg == nil {
            break
        }
        template_args = template_args.appending(arg)
        if template == nil {
            template = &Template { name: &Name { name: "lambda" } }
            st.templates = st.templates.appending(template)
        }
        template.args = template.args.appending(template_val)
    }
    let mutable template_args_constraint: AST = nil
    if st.str.length() > 0 and st.str[0] == 'Q' {
        template_args_constraint = st.constraint_expr()
    }
    let types = st.parmlist(false)
    st.lambda_template_level = old_lambda_template_level
    if template != nil {
        st.templates = st.templates[..<st.templates.length() - 1]
    }
    let mutable call_constraint: AST = nil
    if st.str.length() > 0 and st.str[0] == 'Q' {
        call_constraint = st.constraint_expr()
    }
    if st.str.length() == 0 or st.str[0] != 'E' {
        st.fail("expected E after closure type name")
    }
    st.advance(1)
    let num = st.compact_number()
    return &Closure {
        template_args: template_args,
        template_args_constraint: template_args_constraint,
        types: types,
        num: num,
        call_constraint: call_constraint,
    }
}

// State.template_param_decl parses:
// <template-param-decl> ::= Ty                          # type parameter
// ::= Tk <concept name> [<template-args>] # constrained type parameter
// ::= Tn <type>                   # non-type parameter
// ::= Tt <template-param-decl>* E # template parameter
// ::= Tp <template-param-decl>    # parameter pack
// Returns the new AST to include in the AST we are building and the
// new AST to add to the list of template parameters.
// Returns nil, nil if not looking at a template-param-decl.
function (mutable st: &State).template_param_decl() -> (AST, AST) {
    if st.str.length() < 2 or st.str[0] != 'T' {
        return (nil, nil)
    }
    let mk = function(prefix: string, mutable p: &integer) -> AST {
        let idx = *p
        *p += 1
        return &TemplateParamName { prefix: prefix, index: idx }
    }
    when st.str[1] is {
        'y' => {
            st.advance(2)
            let name = mk("$T", &st.type_template_param_count)
            let tp = &TypeTemplateParam { name: name }
            return (tp, name)
        }
        'k' => {
            let hold = st.parsing_constraint
            st.parsing_constraint = true
            defer function() {
                st.parsing_constraint = hold
            }()
            st.advance(2)
            let (constraint, _) = st.name()
            let name = mk("$T", &st.type_template_param_count)
            let tp = &ConstrainedTypeTemplateParam { name: name, constraint: constraint }
            return (tp, name)
        }
        'n' => {
            st.advance(2)
            let name = mk("$N", &st.non_type_template_param_count)
            let typ = st.demangle_type(false)
            let tp = &NonTypeTemplateParam { name: name, type: typ }
            return (tp, name)
        }
        't' => {
            st.advance(2)
            let name = mk("$TT", &st.template_template_param_count)
            let mutable params: [AST] = nil
            let mutable template: &Template = nil
            let mutable constraint: AST = nil
            loop {
                if st.str.length() == 0 {
                    st.fail("expected closure template parameter")
                }
                if st.str[0] == 'E' {
                    st.advance(1)
                    break
                }
                let off = st.off
                let (param, template_val) = st.template_param_decl()
                if param == nil {
                    st.fail_earlier("expected closure template parameter", st.off - off)
                }
                params = params.appending(param)
                if template == nil {
                    template = &Template { name: &Name { name: "template_template" } }
                    st.templates = st.templates.appending(template)
                }
                template.args = template.args.appending(template_val)
                if st.str.length() > 0 and st.str[0] == 'Q' {
                    constraint = st.constraint_expr()
                    if st.str.length() == 0 or st.str[0] != 'E' {
                        st.fail("expected end of template template parameters after constraint")
                    }
                }
            }
            if template != nil {
                st.templates = st.templates[..<st.templates.length() - 1]
            }
            let tp = &TemplateTemplateParam { name: name, params: params, constraint: constraint }
            return (tp, name)
        }
        'p' => {
            st.advance(2)
            let off = st.off
            let (param, template_val) = st.template_param_decl()
            if param == nil {
                st.fail_earlier("expected lambda template parameter", st.off - off)
            }
            return (&TemplateParamPack { param: param }, template_val)
        }
        _ => {
            return (nil, nil)
        }
    }
}

// State.unnamed_type_name parses:
// <unnamed-type-name> ::= Ut [ <nonnegative number> ] _
function (mutable st: &State).unnamed_type_name() -> AST {
    st.check_char('U')
    st.check_char('t')
    let num = st.compact_number()
    let ret = &UnnamedType { num: num }
    st.subs.add(ret)
    return ret
}

// State.constraint_expr parses a constraint expression. This is just a
// regular expression, but template parameters are handled specially.
function (mutable st: &State).constraint_expr() -> AST {
    st.check_char('Q')
    let hold = st.parsing_constraint
    st.parsing_constraint = true
    defer function() {
        st.parsing_constraint = hold
    }()
    return st.expression()
}

// Recognize a clone suffix.  These are not part of the mangling API,
// but are added by GCC when cloning functions.
function (mutable st: &State).clone_suffix(a: AST) -> AST {
    let mutable i = 0
    if st.str.length() > 1 and st.str[0] == '.' and (is_lower(st.str[1]) or is_digit(st.str[1]) or st.str[1] == '_') {
        i += 2
        while st.str.length() > i and (is_lower(st.str[i]) or is_digit(st.str[i]) or st.str[i] == '_') {
            i += 1
        }
    }
    while st.str.length() > i + 1 and st.str[i] == '.' and is_digit(st.str[i + 1]) {
        i += 2
        while st.str.length() > i and is_digit(st.str[i]) {
            i += 1
        }
    }
    let suffix = st.str[..<i]
    st.advance(i)
    return &Clone { base: a, suffix: suffix }
}

// Substitutions is the list of substitution candidates that may
// appear later in the string.
type Substitutions = [AST]

// Substitutions.add adds a new substitution candidate.
function (mutable subs: &Substitutions).add(a: AST) {
    *subs = (*subs).appending(a)
}

// sub_ast maps standard substitution codes to the corresponding AST.
let sub_ast: {byte: AST} = {
    't': &Name { name: "std" },
    'a': &Qualified { scope: &Name { name: "std" }, name: &Name { name: "allocator" } },
    'b': &Qualified { scope: &Name { name: "std" }, name: &Name { name: "basic_string" } },
    's': &Qualified { scope: &Name { name: "std" }, name: &Name { name: "string" } },
    'i': &Qualified { scope: &Name { name: "std" }, name: &Name { name: "istream" } },
    'o': &Qualified { scope: &Name { name: "std" }, name: &Name { name: "ostream" } },
    'd': &Qualified { scope: &Name { name: "std" }, name: &Name { name: "iostream" } },
}

// verbose_ast maps standard substitution codes to the long form of the
// corresponding AST.  We use this when the Verbose option is used, to
// match the standard demangler.
let verbose_ast: {byte: AST} = {
    't': &Name { name: "std" },
    'a': &Qualified { scope: &Name { name: "std" }, name: &Name { name: "allocator" } },
    'b': &Qualified { scope: &Name { name: "std" }, name: &Name { name: "basic_string" } },
    's': &Template { name: &Qualified { scope: &Name { name: "std" }, name: &Name { name: "basic_string" } }, args: [&BuiltinType { name: "char" }, &Template { name: &Qualified { scope: &Name { name: "std" }, name: &Name { name: "char_traits" } }, args: [&BuiltinType { name: "char" }] }, &Template { name: &Qualified { scope: &Name { name: "std" }, name: &Name { name: "allocator" } }, args: [&BuiltinType { name: "char" }] }] },
    'i': &Template { name: &Qualified { scope: &Name { name: "std" }, name: &Name { name: "basic_istream" } }, args: [&BuiltinType { name: "char" }, &Template { name: &Qualified { scope: &Name { name: "std" }, name: &Name { name: "char_traits" } }, args: [&BuiltinType { name: "char" }] }] },
    'o': &Template { name: &Qualified { scope: &Name { name: "std" }, name: &Name { name: "basic_ostream" } }, args: [&BuiltinType { name: "char" }, &Template { name: &Qualified { scope: &Name { name: "std" }, name: &Name { name: "char_traits" } }, args: [&BuiltinType { name: "char" }] }] },
    'd': &Template { name: &Qualified { scope: &Name { name: "std" }, name: &Name { name: "basic_iostream" } }, args: [&BuiltinType { name: "char" }, &Template { name: &Qualified { scope: &Name { name: "std" }, name: &Name { name: "char_traits" } }, args: [&BuiltinType { name: "char" }] }] },
}

// State.substitution parses:
// <substitution> ::= S <seq-id> _
// ::= S_
// ::= St
// ::= Sa
// ::= Sb
// ::= Ss
// ::= Si
// ::= So
// ::= Sd
function (mutable st: &State).substitution(for_prefix: boolean) -> AST {
    st.check_char('S')
    if st.str.length() == 0 {
        st.fail("missing substitution index")
    }
    let c = st.str[0]
    let off = st.off
    if c == '_' or is_digit(c) or is_upper(c) {
        let id = st.seq_id(false)
        if id >= st.subs.length() {
            st.fail_earlier(fmt::sprintf("substitution index out of range (%d >= %d)", id, st.subs.length()), st.off - off)
        }
        let ret = st.subs[id]
        let mutable copy_templates = st.templates
        let mutable old_lambda_template_level: [integer] = nil
        let push_template = function(template: &Template) {
            copy_templates = copy_templates.appending(template)
            old_lambda_template_level = old_lambda_template_level.appending(st.lambda_template_level)
            st.lambda_template_level = 0
        }
        let pop_template = function() {
            copy_templates = copy_templates[..<copy_templates.length() - 1]
            st.lambda_template_level = old_lambda_template_level[old_lambda_template_level.length() - 1]
            old_lambda_template_level = old_lambda_template_level[..<old_lambda_template_level.length() - 1]
        }
        let copy = function(a: AST) -> AST {
            let mutable index: integer = 0
            when a is {
                &Typed as a => {
                    {
                        let (_, ok) = try_as<&Template>(a.name)
                        if ok {
                            pop_template()
                        }
                    }
                    return nil
                }
                &Closure => {
                    st.lambda_template_level = old_lambda_template_level[old_lambda_template_level.length() - 1]
                    old_lambda_template_level = old_lambda_template_level[..<old_lambda_template_level.length() - 1]
                    return nil
                }
                &TemplateParam as a => {
                    index = a.index
                }
                &LambdaAuto as a => {
                    index = a.index
                }
                _ => {
                    return nil
                }
            }
            if st.parsing_constraint {
                return &Name { name: fmt::sprintf("T%d", index) }
            }
            if st.lambda_template_level > 0 {
                {
                    let (_, ok) = try_as<&LambdaAuto>(a)
                    if ok {
                        return nil
                    }
                }
                return &LambdaAuto { index: index }
            }
            let mutable template: &Template = nil
            if copy_templates.length() > 0 {
                template = copy_templates[copy_templates.length() - 1]
            } else {
                {
                    let (rt, ok) = try_as<&Template>(ret)
                    if ok {
                        template = rt
                    } else {
                        st.fail_earlier("substituted template parameter not in scope of template", st.off - off)
                    }
                }
            }
            if template == nil {
                return &TemplateParam { index: index, template: nil }
            }
            if index >= template.args.length() {
                st.fail_earlier(fmt::sprintf("substituted template index out of range (%d >= %d)", index, template.args.length()), st.off - off)
            }
            return &TemplateParam { index: index, template: template }
        }
        let mutable seen = ({AST: boolean})::new()
        let skip = function(a: AST) -> boolean {
            when a is {
                &Typed as a => {
                    {
                        let (template, ok) = try_as<&Template>(a.name)
                        if ok {
                            push_template(template)
                        }
                    }
                    return false
                }
                &Closure => {
                    old_lambda_template_level = old_lambda_template_level.appending(st.lambda_template_level)
                    st.lambda_template_level = copy_templates.length() + 1
                    return false
                }
                &TemplateParam | &LambdaAuto => {
                    return false
                }
            }
            if seen[a] {
                return true
            }
            seen[a] = true
            return false
        }
        {
            let c = ret.copy(copy, skip)
            if c != nil {
                return c
            }
        }
        return ret
    } else {
        st.advance(1)
        let mutable m = sub_ast
        if st.verbose {
            m = verbose_ast
        }
        if for_prefix and st.str.length() > 0 and (st.str[0] == 'C' or st.str[0] == 'D') {
            m = verbose_ast
        }
        let (mutable a, ok) = m[c]
        if not ok {
            st.fail_earlier("unrecognized substitution code", 1)
        }
        if st.str.length() > 0 and st.str[0] == 'B' {
            a = st.tagged_name(a)
            st.subs.add(a)
        }
        return a
    }
}

// is_digit returns whetner c is a digit for demangling purposes.
function is_digit(c: byte) -> boolean {
    return c >= '0' and c <= '9'
}

// is_upper returns whether c is an upper case letter for demangling purposes.
function is_upper(c: byte) -> boolean {
    return c >= 'A' and c <= 'Z'
}

// is_lower returns whether c is a lower case letter for demangling purposes.
function is_lower(c: byte) -> boolean {
    return c >= 'a' and c <= 'z'
}

// simplify replaces template parameters with their expansions, and
// merges qualifiers.
function simplify(a: AST) -> AST {
    let mutable seen = ({AST: boolean})::new()
    let skip = function(a: AST) -> boolean {
        if seen[a] {
            return true
        }
        seen[a] = true
        return false
    }
    {
        let r = a.copy(simplify_one, skip)
        if r != nil {
            return r
        }
    }
    return a
}

// simplify_one simplifies a single AST.  It returns nil if there is
// nothing to do.
function simplify_one(a: AST) -> AST {
    when a is {
        &TemplateParam as a => {
            if a.template != nil and a.index < a.template.args.length() {
                return a.template.args[a.index]
            }
        }
        &MethodWithQualifiers as a => {
            {
                let (m, ok) = try_as<&MethodWithQualifiers>(a.method)
                if ok {
                    let mutable ref = a.ref_qualifier
                    if ref == "" {
                        ref = m.ref_qualifier
                    } else if m.ref_qualifier != "" {
                        if ref == "&" or m.ref_qualifier == "&" {
                            ref = "&"
                        }
                    }
                    return &MethodWithQualifiers { method: m.method, qualifiers: merge_qualifiers(a.qualifiers, m.qualifiers), ref_qualifier: ref }
                }
            }
            {
                let (t, ok) = try_as<&TypeWithQualifiers>(a.method)
                if ok {
                    return &MethodWithQualifiers { method: t.base, qualifiers: merge_qualifiers(a.qualifiers, t.qualifiers), ref_qualifier: a.ref_qualifier }
                }
            }
        }
        &TypeWithQualifiers as a => {
            {
                let (ft, ok) = try_as<&FunctionType>(a.base)
                if ok {
                    return &MethodWithQualifiers { method: ft, qualifiers: a.qualifiers, ref_qualifier: "" }
                }
            }
            {
                let (t, ok) = try_as<&TypeWithQualifiers>(a.base)
                if ok {
                    return &TypeWithQualifiers { base: t.base, qualifiers: merge_qualifiers(a.qualifiers, t.qualifiers) }
                }
            }
            {
                let (m, ok) = try_as<&MethodWithQualifiers>(a.base)
                if ok {
                    return &MethodWithQualifiers { method: m.method, qualifiers: merge_qualifiers(a.qualifiers, m.qualifiers), ref_qualifier: m.ref_qualifier }
                }
            }
        }
        &ReferenceType as a => {
            {
                let (rt, ok) = try_as<&ReferenceType>(a.base)
                if ok {
                    return rt
                }
            }
            {
                let (rrt, ok) = try_as<&RvalueReferenceType>(a.base)
                if ok {
                    return &ReferenceType { base: rrt.base }
                }
            }
        }
        &RvalueReferenceType as a => {
            {
                let (rrt, ok) = try_as<&RvalueReferenceType>(a.base)
                if ok {
                    return rrt
                }
            }
            {
                let (rt, ok) = try_as<&ReferenceType>(a.base)
                if ok {
                    return rt
                }
            }
        }
        &ArrayType as a => {
            {
                let (q, ok) = try_as<&TypeWithQualifiers>(a.element)
                if ok {
                    return &TypeWithQualifiers { base: &ArrayType { dimension: a.dimension, element: q.base }, qualifiers: q.qualifiers }
                }
            }
        }
        &PackExpansion as a => {
            if a.pack != nil {
                let mutable exprs = ([AST])::with_length(a.pack.args.length())
                for (i, arg) in a.pack.args {
                    let copy = function(sub: AST) -> AST {
                        if sub == a.pack {
                            return arg
                        }
                        return nil
                    }
                    let mutable seen = ({AST: boolean})::new()
                    let skip = function(sub: AST) -> boolean {
                        {
                            let (_, ok) = try_as<&PackExpansion>(sub)
                            if ok {
                                return true
                            }
                        }
                        if seen[sub] {
                            return true
                        }
                        seen[sub] = true
                        return false
                    }
                    let mutable b = a.base.copy(copy, skip)
                    if b == nil {
                        b = a.base
                    }
                    exprs[i] = simplify(b)
                }
                return &ExprList { exprs: exprs }
            }
        }
    }
    return nil
}

// State.find_argument_pack walks the AST looking for the argument pack for a
// pack expansion.  We find it via a template parameter.
function (st: &State).find_argument_pack(a: AST) -> &ArgumentPack {
    let mutable seen = ({AST: boolean})::new()
    let mutable ret: &ArgumentPack = nil
    a.traverse(function(a: AST) -> boolean {
        if ret != nil {
            return false
        }
        when a is {
            &TemplateParam as a => {
                if a.template == nil or a.index >= a.template.args.length() {
                    return true
                }
                {
                    let (pack, ok) = try_as<&ArgumentPack>(a.template.args[a.index])
                    if ok {
                        ret = pack
                        return false
                    }
                }
            }
            &PackExpansion | &Closure | &Name => {
                return false
            }
            &TaggedName | &Operator | &BuiltinType | &FunctionParam => {
                return false
            }
            &UnnamedType | &FixedType | &DefaultArg => {
                return false
            }
        }
        if seen[a] {
            return false
        }
        seen[a] = true
        return true
    })
    return ret
}

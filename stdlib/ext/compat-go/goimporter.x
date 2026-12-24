// X standard library: Go package importer compatibility (module goimporter)
//
// Implements go/importer over go/build, go/scanner and go/types:
// Default, For and ForCompiler construct importers that resolve package
// source through go/build (GOROOT/GOPATH) or a caller-supplied source
// lookup function.  Import scans the package's Go files, collects the
// package name and top-level declarations, and populates a go/types
// Package scope with Func/TypeName/Var/Const objects.  Compiled export data
// from .a files is not understood by X, so lookup compilers without source
// return an explicit error.

module goimporter

import errors
import filesystem
import gobuild
import goscanner
import gotoken
import gotypes

alias GoImporterLookup = function(string) -> Result<string, Error>;

record GoImporter {
    compiler: string,
    lookup: Option<GoImporterLookup>,
    fset: GoFileSet,
}

record GoImporterToken {
    tok: integer,
    lit: string,
    pos: integer,
    line: integer,
}

function goimporter_call_lookup(fn: GoImporterLookup, path: string) -> Result<string, Error> {
    return fn(path)
}

function goimporter_default() -> GoImporter {
    return GoImporter(compiler: "gc", lookup: Option.none, fset: gotoken.new_file_set())
}

function goimporter_for(compiler: string, lookup: GoImporterLookup) -> GoImporter {
    return GoImporter(compiler: compiler, lookup: Option.some(value: lookup), fset: gotoken.new_file_set())
}

function goimporter_for_compiler(fset: GoFileSet, compiler: string, lookup: GoImporterLookup) -> GoImporter {
    return GoImporter(compiler: compiler, lookup: Option.some(value: lookup), fset: fset)
}

function goimporter_tokenize(source: string) -> [GoImporterToken] {
    let mutable scanner = goscanner.new(source, false)
    let mutable tokens: [GoImporterToken] = []
    let mutable done = false
    while not done {
        let tok = goscanner.scan(scanner)
        if tok == gotoken.EOF then {
            done = true
        } else {
            tokens.push(GoImporterToken(tok: tok, lit: scanner.literal, pos: scanner.token_pos, line: scanner.line))
        }
    }
    return tokens
}

function goimporter_register(pkg: GoTypePackage, kind: integer, name: string, pos: integer) {
    if name.length() == 0 then { return }
    let mutable obj = gotypes.new_var(0, pos, Option.some(value: pkg), name, gotypes.basic(0))
    if kind == 0 then {
        let sig = gotypes.new_signature(Option.none, gotypes.basic(0), gotypes.basic(0), false)
        obj = gotypes.new_func(pos, Option.some(value: pkg), name, sig)
    } else if kind == 1 then {
        obj = gotypes.new_type_name(pos, Option.some(value: pkg), name, gotypes.basic(0), false)
    } else if kind == 3 then {
        obj = gotypes.new_const(pos, Option.some(value: pkg), name, gotypes.basic(0), "")
    }
    let mutable scope = pkg.scope
    gotypes.scope_insert(scope, obj)
    let mutable out = pkg
    out.scope = scope
}

function goimporter_is_open(tok: integer) -> boolean {
    return tok == gotoken.LPAREN or tok == gotoken.LBRACK or tok == gotoken.LBRACE
}

function goimporter_is_close(tok: integer) -> boolean {
    return tok == gotoken.RPAREN or tok == gotoken.RBRACK or tok == gotoken.RBRACE
}

// Skip the remainder of a declaration/expression up to the next top-level
// semicolon or closing parenthesis of the enclosing declaration group.
function goimporter_skip_spec(tokens: [GoImporterToken], start: integer) -> integer {
    let mutable i = start
    let mutable depth = 0
    while i < tokens.length() {
        let tok = tokens[i].tok
        if depth == 0 and (tok == gotoken.SEMICOLON or tok == gotoken.RPAREN) then {
            return i
        }
        if depth == 0 and i > start and tokens[i].line > tokens[i - 1].line then {
            if tok == gotoken.FUNC or tok == gotoken.TYPE or tok == gotoken.VAR or tok == gotoken.CONST or tok == gotoken.IMPORT then {
                return i
            }
        }
        if goimporter_is_open(tok) then {
            depth += 1
        } else if goimporter_is_close(tok) then {
            if depth > 0 then { depth -= 1 }
        }
        i += 1
    }
    return i
}

function goimporter_parse_names(tokens: [GoImporterToken], start: integer, kind: integer, pkg: GoTypePackage) -> integer {
    let mutable j = start
    let mutable naming = true
    while naming and j < tokens.length() {
        if tokens[j].tok != gotoken.IDENT then {
            naming = false
        } else {
            goimporter_register(pkg, kind, tokens[j].lit, tokens[j].pos)
            j += 1
            if j < tokens.length() and tokens[j].tok == gotoken.COMMA then {
                j += 1
            } else {
                naming = false
            }
        }
    }
    return j
}

function goimporter_skip_group_spec(tokens: [GoImporterToken], start: integer) -> integer {
    let mutable i = start
    let mutable depth = 0
    while i < tokens.length() {
        let tok = tokens[i].tok
        if depth == 0 and tok == gotoken.RPAREN then { return i }
        if depth == 0 and i > start and tokens[i].line > tokens[i - 1].line then { return i }
        if goimporter_is_open(tok) then {
            depth += 1
        } else if goimporter_is_close(tok) then {
            if depth > 0 then { depth -= 1 }
        }
        i += 1
    }
    return i
}

function goimporter_parse_group(tokens: [GoImporterToken], start: integer, kind: integer, pkg: GoTypePackage) -> integer {
    let mutable i = start
    while i < tokens.length() {
        let tok = tokens[i].tok
        if tok == gotoken.RPAREN then {
            return i + 1
        }
        if tok == gotoken.SEMICOLON then {
            i += 1
        } else if kind == 1 then {
            if tok == gotoken.IDENT then {
                goimporter_register(pkg, 1, tokens[i].lit, tokens[i].pos)
            }
            i = goimporter_skip_group_spec(tokens, i + 1)
        } else {
            let j = goimporter_parse_names(tokens, i, kind, pkg)
            i = goimporter_skip_group_spec(tokens, j)
        }
    }
    return i
}

function goimporter_package_name(tokens: [GoImporterToken]) -> string {
    let mutable i = 0
    while i < tokens.length() {
        if tokens[i].tok == gotoken.PACKAGE and i + 1 < tokens.length() and tokens[i + 1].tok == gotoken.IDENT then {
            return tokens[i + 1].lit
        }
        i += 1
    }
    return ""
}

function goimporter_scan_decls(tokens: [GoImporterToken], pkg: GoTypePackage) {
    let mutable i = 0
    let mutable brace_depth = 0
    while i < tokens.length() {
        let tok = tokens[i].tok
        if tok == gotoken.LBRACE then {
            brace_depth += 1
            i += 1
        } else if tok == gotoken.RBRACE then {
            if brace_depth > 0 then { brace_depth -= 1 }
            i += 1
        } else if brace_depth == 0 and tok == gotoken.FUNC then {
            let mutable j = i + 1
            if j < tokens.length() and tokens[j].tok == gotoken.LPAREN then {
                let mutable depth = 0
                let mutable skipping = true
                while j < tokens.length() and skipping {
                    if tokens[j].tok == gotoken.LPAREN then { depth += 1 }
                    else if tokens[j].tok == gotoken.RPAREN then {
                        depth -= 1
                        if depth == 0 then { skipping = false }
                    }
                    j += 1
                }
            }
            if j < tokens.length() and tokens[j].tok == gotoken.IDENT then {
                goimporter_register(pkg, 0, tokens[j].lit, tokens[j].pos)
            }
            i += 1
        } else if brace_depth == 0 and (tok == gotoken.TYPE or tok == gotoken.VAR or tok == gotoken.CONST) then {
            let mutable kind = 1
            if tok == gotoken.VAR then { kind = 2 } else if tok == gotoken.CONST then { kind = 3 }
            let mutable j = i + 1
            if j < tokens.length() and tokens[j].tok == gotoken.LPAREN then {
                i = goimporter_parse_group(tokens, j + 1, kind, pkg)
            } else if kind == 1 then {
                if j < tokens.length() and tokens[j].tok == gotoken.IDENT then {
                    goimporter_register(pkg, 1, tokens[j].lit, tokens[j].pos)
                }
                i = goimporter_skip_spec(tokens, j + 1)
            } else {
                let after_names = goimporter_parse_names(tokens, j, kind, pkg)
                i = goimporter_skip_spec(tokens, after_names)
            }
        } else {
            i += 1
        }
    }
}

function goimporter_merge_file(tokens: [GoImporterToken], pkg: GoTypePackage) {
    goimporter_scan_decls(tokens, pkg)
}

function goimporter_build_package(path: string, sources: [string]) -> Result<GoTypePackage, Error> {
    if sources.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "goimporter: no Go source files for package " + path))
    }
    let first_tokens = goimporter_tokenize(sources[0])
    let name = goimporter_package_name(first_tokens)
    if name.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "goimporter: missing package clause in " + path))
    }
    let pkg = gotypes.new_package(path, name)
    let mutable i = 0
    while i < sources.length() {
        let tokens = goimporter_tokenize(sources[i])
        goimporter_scan_decls(tokens, pkg)
        i += 1
    }
    let mutable out = pkg
    gotypes.package_mark_complete(out)
    return Result.ok(value: out)
}

function goimporter_import(imp: GoImporter, path: string) -> Result<GoTypePackage, Error> {
    let mutable has_lookup = false
    let mutable lookup_source: Result<string, Error> = Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "goimporter: no lookup"))
    when imp.lookup is {
        Option.some(value: fn) => {
            has_lookup = true
            lookup_source = goimporter_call_lookup(fn, path)
        }
        Option.none => { }
    }
    if has_lookup then {
        when lookup_source is {
            Result.ok(value: source) => {
                let mutable sources: [string] = []
                sources.push(source)
                return goimporter_build_package(path, sources)
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let built = gobuild.import(path, "", 0)
    let mutable bp = gobuild.empty_package()
    when built is {
        Result.ok(value: p) => { bp = p }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if bp.dir.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "goimporter: cannot locate package " + path))
    }
    let mutable sources: [string] = []
    let mutable i = 0
    while i < bp.go_files.length() {
        let filename = bp.dir + "/" + bp.go_files[i]
        let content = filesystem.read_text(filename)
        when content is {
            Result.ok(value: text) => { sources.push(text) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        i += 1
    }
    return goimporter_build_package(path, sources)
}

function goimporter_compiler_string(imp: GoImporter) -> string {
    return imp.compiler
}

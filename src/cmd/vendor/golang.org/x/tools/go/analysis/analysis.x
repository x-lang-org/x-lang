// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/analysis/analysis.x
module analysis

import flag
import fmt
import go.ast
import go.token
import go.types
import reflect
import time

// An Analyzer describes an analysis function and its options.
export struct Analyzer {
    export name: string,
    export doc: string,
    export url: string,
    export flags: flag::FlagSet,
    export run: (&Pass) -> (any, Error),
    export run_despite_errors: boolean,
    export requires: [&Analyzer],
    export result_type: reflect::Type,
    export fact_types: [Fact],
}

export function (a: &Analyzer).string() -> string {
    return a.name
}

// A Pass provides information to the Run function that
// applies a specific analyzer to a single Go package.
// It forms the interface between the analysis logic and the driver
// program, and has both input and an output components.
// As in a compiler, one pass may depend on the result computed by another.
// The Run function should not call any of the Pass functions concurrently.
export struct Pass {
    export analyzer: &Analyzer,
    export fset: &token::FileSet,
    export files: [&ast::File],
    export other_files: [string],
    export ignored_files: [string],
    export pkg: &types::Package,
    export types_info: &types::Info,
    export types_sizes: types::Sizes,
    export type_errors: [types::ErrorValue],
    export module: &Module,
    export report: (Diagnostic) -> unit,
    export result_of: {&Analyzer: any},
    export read_file: (string) -> ([byte], Error),
    export import_object_fact: (types::Object, Fact) -> boolean,
    export import_package_fact: (&types::Package, Fact) -> boolean,
    export export_object_fact: (types::Object, Fact) -> unit,
    export export_package_fact: (Fact) -> unit,
    export all_package_facts: () -> [PackageFact],
    export all_object_facts: () -> [ObjectFact],
}

// PackageFact is a package together with an associated fact.
export struct PackageFact {
    export package: &types::Package,
    export fact: Fact,
}

// ObjectFact is an object together with an associated fact.
export struct ObjectFact {
    export object: types::Object,
    export fact: Fact,
}

// Pass.reportf is a helper function that reports a Diagnostic using the
// specified position and formatted error message.
export function (pass: &Pass).reportf(pos: token::Pos, format: string, args: [any]...) {
    let msg = fmt::sprintf(format, args...)
    pass.report(Diagnostic { pos: pos, message: msg })
}

// The Range interface provides a range. It's equivalent to and satisfied by
// ast.Node.
export interface Range {
    function pos() -> token::Pos
    function end() -> token::Pos
}

// Pass.report_rangef is a helper function that reports a Diagnostic using the
// range provided. ast.Node values can be passed in as the range because
// they satisfy the Range interface.
export function (pass: &Pass).report_rangef(rng: Range, format: string, args: [any]...) {
    let msg = fmt::sprintf(format, args...)
    pass.report(Diagnostic { pos: rng.pos(), end: rng.end(), message: msg })
}

export function (mutable pass: &Pass).string() -> string {
    return fmt::sprintf("%s@%s", pass.analyzer.name, pass.pkg.path())
}

// A Fact is an intermediate fact produced during analysis.
// Each fact is associated with a named declaration (a types.Object) or
// with a package as a whole. A single object or package may have
// multiple associated facts, but only one of any particular fact type.
// A Fact represents a predicate such as "never returns", but does not
// represent the subject of the predicate such as "function F" or "package P".
// Facts may be produced in one analysis pass and consumed by another
// analysis pass even if these are in different address spaces.
// If package P imports Q, all facts about Q produced during
// analysis of that package will be available during later analysis of P.
// Facts are analogous to type export data in a build system:
// just as export data enables separate compilation of several passes,
// facts enable "separate analysis".
// Each pass (a, p) starts with the set of facts produced by the
// same analyzer a applied to the packages directly imported by p.
// The analysis may add facts to the set, and they may be exported in turn.
// An analysis's Run function may retrieve facts by calling
// Pass.Import{Object,Package}Fact and update them using
// Pass.Export{Object,Package}Fact.
// A fact is logically private to its Analysis. To pass values
// between different analyzers, use the results mechanism;
// see Analyzer.Requires, Analyzer.ResultType, and Pass.ResultOf.
// A Fact type must be a pointer.
// Facts are encoded and decoded using encoding/gob.
// A Fact may implement the GobEncoder/GobDecoder interfaces
// to customize its encoding. Fact encoding should not fail.
// A Fact should not be modified once exported.
export interface Fact {
    function a_fact()
}

// A Module describes the module to which a package belongs.
export struct Module {
    export path: string `json:"Path"`,
    export version: string `json:"Version"`,
    export replace: &Module `json:"Replace"`,
    export time: &time::Time `json:"Time"`,
    export main: boolean `json:"Main"`,
    export indirect: boolean `json:"Indirect"`,
    export dir: string `json:"Dir"`,
    export go_mod: string `json:"GoMod"`,
    export go_version: string `json:"GoVersion"`,
    export error: &ModuleError `json:"Error"`,
}

// ModuleError holds errors loading a module.
export struct ModuleError {
    export err: string `json:"Err"`,
}

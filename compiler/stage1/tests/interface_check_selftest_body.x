// X stage1 self-hosting compiler: interface checker selftest body (template)
//
// Assertions for the flat bundle compiled into tests/interface_check_selftest.x
// by tools/interface_check_generate_selftest.py.  The body has no module
// declaration and no imports; it relies on the bundle banner importing errors,
// floattext, strings and testing and on the flat stage1_parser_ /
// stage1_interface_check_ function names.
//
// Expected diagnostics (messages and 1-based line/column positions) match the
// OCaml interface_check.ml checker as observed through the stage0 compiler.
//
// Run from the repository root (no X_STDLIB required):
//   ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/interface_check_selftest.x

function iface_selftest_parse_ok(label: string, source: string) -> Stage1AstProgram {
    when stage1_parser_parse(source) is {
        Result.ok(value: program) => { return program }
        Result.error(problem: e) => {
            testing.fail(label + ": expected parse to succeed but got "
                + string(e.line) + ":" + string(e.column) + ": " + e.message)
        }
    }
    return Stage1AstProgram(
        module_name: Option.none,
        declarations: [],
        module_imports: [],
        constant_modules: [],
        decl_exports: [],
        module_exports: [],
        module_symbols: [])
}

function iface_selftest_expect_ok(label: string, source: string) {
    let program = iface_selftest_parse_ok(label, source)
    when stage1_interface_check_program(program) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            testing.fail(label + ": expected interface check to succeed but got "
                + string(e.line) + ":" + string(e.column) + ": " + e.message)
        }
    }
}

function iface_selftest_expect_error(label: string, source: string, expected_line: integer, expected_column: integer, expected_message: string) -> Stage1InterfaceError {
    let program = iface_selftest_parse_ok(label, source)
    when stage1_interface_check_program(program) is {
        Result.ok(value: _) => {
            testing.fail(label + ": expected interface check to fail but it succeeded")
        }
        Result.error(problem: e) => {
            testing.equal(e.line, expected_line, label + ": error line")
            testing.equal(e.column, expected_column, label + ": error column")
            testing.equal(e.message, expected_message, label + ": error message")
            return e
        }
    }
    return Stage1InterfaceError(message: "", line: 0, column: 0)
}

// ---------------------------------------------------------------- declaration checks

function test_duplicate_interface_name() {
    iface_selftest_expect_error("duplicate-interface-name",
        `interface Same {
    function ping(self),
}

interface Same {
    function pong(self),
}

function main() {}
`,
        5, 1,
        "interface `Same` is declared more than once (first declaration at line 1, column 1)")
}

function test_duplicate_method_name() {
    iface_selftest_expect_error("duplicate-method-name",
        `interface Dup {
    function ping(self) -> integer,
    function ping(self) -> integer,
}

function main() {}
`,
        3, 5,
        "interface `Dup` declares method `ping` more than once")
}

function test_duplicate_type_params() {
    iface_selftest_expect_error("duplicate-interface-type-param",
        `interface BadGeneric<T, T> {
    function f(self) -> T,
}

function main() {}
`,
        1, 1,
        "interface `BadGeneric` declares type parameter `T` more than once")
    iface_selftest_expect_error("duplicate-method-type-param",
        `interface BadMethod<T> {
    function f<U, U>(self) -> T,
}

function main() {}
`,
        2, 5,
        "interface `BadMethod` method `f` declares type parameter `U` more than once")
}

function test_duplicate_parameter_name() {
    iface_selftest_expect_error("duplicate-parameter-name",
        `interface BadParam {
    function f(self, x: integer, x: string),
}

function main() {}
`,
        2, 34,
        "interface `BadParam` method `f` has duplicate parameter `x`")
}

function test_self_param_errors() {
    iface_selftest_expect_error("self-not-first",
        `interface BadSelf {
    function f(x: integer, self),
}

function main() {}
`,
        2, 28,
        "interface `BadSelf` method `f` must declare `self` as its first parameter")
    iface_selftest_expect_error("duplicate-self",
        `interface TwoSelf {
    function f(self, self),
}

function main() {}
`,
        2, 22,
        "interface `TwoSelf` method `f` declares `self` more than once")
}

// ---------------------------------------------------------------- accepted programs

function test_valid_interface_accepted() {
    iface_selftest_expect_ok("valid-interface",
        `interface Printable<T> {
    function show(self) -> string,
    function value<U>(index: integer, fallback: U = 0) -> U,
    function reset(mutable self, items: [T], table: {string: integer}) -> unit,
}

function main() {}
`)
}

function test_valid_record_impl_accepted() {
    iface_selftest_expect_ok("valid-record-impl",
        `interface Printable {
    function label(self) -> string,
    function size(self) -> integer,
}

record PrintableImpl {
    name: string,
    count: integer,
    function label(self) -> string { return self.name }
    function size(self) -> integer { return self.count }
}

function main() {}
`)
    iface_selftest_expect_ok("valid-mutable-self",
        `interface Counter {
    function bump(mutable self) -> integer,
}

record CounterImpl {
    value: integer,
    function bump(mutable self) -> integer { return 1 }
}

function main() {}
`)
}

function test_marker_orphan_and_ignored_records() {
    iface_selftest_expect_ok("marker-orphan-ignored",
        `interface Marker {
}

interface Named {
    function show(self) -> string,
}

record MarkerImpl {
    value: integer,
}

record TraitImpl {
    function show(self) -> integer { return 1 }
}

record NamedRec {
    function show(self) -> integer { return 1 }
}

record Impl {
    value: integer,
}

function main() {}
`)
}

function test_conservative_generic_alias_self_any() {
    iface_selftest_expect_ok("conservative-compat",
        `alias Label = string

interface GenericIface<T> {
    function get(self, key: T) -> T,
    function label(self) -> Label,
}

record GenericIfaceImpl<T> {
    function get(self, key: T) -> T { return 1 }
    function label(self) -> string { return 1 }
}

interface Box<T> {
    function set(self, value: T) -> T,
}

record BoxImpl<T> {
    function set(self, value: integer) -> string { return 1 }
}

interface Clone {
    function clone(self) -> Self,
}

record CloneImpl {
    function clone(self) -> integer { return 1 }
}

interface Dyn {
    function take(self, value: any) -> any,
}

record DynImpl {
    function take(self, value: integer) -> string { return 1 }
}

function main() {}
`)
}

function test_union_normalization_and_named_match() {
    iface_selftest_expect_ok("union-order-insensitive",
        `interface MixOk {
    function mix(self) -> integer | string,
}

record MixOkImpl {
    function mix(self) -> string | integer { return 1 }
}

function main() {}
`)
    iface_selftest_expect_ok("named-generic-match",
        `interface NamedOk {
    function box(self) -> Result<integer, string>,
}

record NamedOkImpl {
    function box(self) -> Result<integer, string> { return 1 }
}

function main() {}
`)
}

function test_legacy_program_unaffected() {
    iface_selftest_expect_ok("legacy-program",
        `alias Num = integer

choice Color {
    red,
    blue,
}

record TraitImpl {
    x: integer,
    function ping(self) -> string { return "p" }
}

constant LIMIT: integer = 10

function main() -> integer {
    return LIMIT
}
`)
}

// ---------------------------------------------------------------- record implementation errors

function test_missing_method() {
    iface_selftest_expect_error("missing-method",
        `interface Greeter {
    function hello(self) -> string,
    function bye(self) -> string,
}

record GreeterImpl {
    function hello(self) -> string { return "hi" }
}

function main() {}
`,
        6, 1,
        "record `GreeterImpl` does not implement interface `Greeter`: missing method `bye`")
}

function test_parameter_count_mismatch() {
    iface_selftest_expect_error("parameter-count-plural",
        `interface Adder {
    function add(self, a: integer, b: integer) -> integer,
}

record AdderImpl {
    function add(self, a: integer) -> integer { return a }
}

function main() {}
`,
        6, 5,
        "record `AdderImpl` method `add` does not match interface `Adder`: parameter count mismatch (interface has 3 parameters, record has 2)")
    iface_selftest_expect_error("parameter-count-singular",
        `interface Single {
    function ping(self) -> integer,
}

record SingleImpl {
    function ping() -> integer { return 1 }
}

function main() {}
`,
        6, 5,
        "record `SingleImpl` method `ping` does not match interface `Single`: parameter count mismatch (interface has 1 parameter, record has 0)")
}

function test_receiver_mismatch() {
    iface_selftest_expect_error("receiver-mismatch",
        `interface Receiver {
    function bump(self) -> integer,
}

record ReceiverImpl {
    function bump(x: integer) -> integer { return x }
}

function main() {}
`,
        6, 5,
        "record `ReceiverImpl` method `bump` does not match interface `Receiver`: receiver mismatch at parameter 1 (interface expects `self`, record does not use `self`)")
    iface_selftest_expect_error("receiver-mismatch-inverse",
        `interface Plain {
    function ping(value: integer) -> integer,
}

record PlainImpl {
    function ping(self) -> integer { return 1 }
}

function main() {}
`,
        6, 5,
        "record `PlainImpl` method `ping` does not match interface `Plain`: receiver mismatch at parameter 1 (interface does not use `self`, record uses `self`)")
}

function test_receiver_mutability_mismatch() {
    iface_selftest_expect_error("receiver-mutability-mismatch",
        `interface Mut {
    function bump(mutable self) -> integer,
}

record MutImpl {
    function bump(self) -> integer { return 1 }
}

function main() {}
`,
        6, 5,
        "record `MutImpl` method `bump` does not match interface `Mut`: receiver mutability mismatch (interface expects `mutable self`, record has `self`)")
    iface_selftest_expect_error("receiver-mutability-mismatch-inverse",
        `interface MutFree {
    function bump(self) -> integer,
}

record MutFreeImpl {
    function bump(mutable self) -> integer { return 1 }
}

function main() {}
`,
        6, 5,
        "record `MutFreeImpl` method `bump` does not match interface `MutFree`: receiver mutability mismatch (interface expects `self`, record has `mutable self`)")
}

function test_parameter_type_mismatch() {
    iface_selftest_expect_error("parameter-type-mismatch",
        `interface Sink {
    function put(self, value: integer) -> integer,
}

record SinkImpl {
    function put(self, value: string) -> integer { return 1 }
}

function main() {}
`,
        6, 5,
        "record `SinkImpl` method `put` does not match interface `Sink`: parameter 2 (`value`) type mismatch (interface expects `integer`, record has `string`)")
    iface_selftest_expect_error("parameter-type-mismatch-record-name",
        `interface Sink {
    function put(self, value: integer) -> integer,
}

record SinkImpl {
    function put(self, input: string) -> integer { return 1 }
}

function main() {}
`,
        6, 5,
        "record `SinkImpl` method `put` does not match interface `Sink`: parameter 2 (`input`) type mismatch (interface expects `integer`, record has `string`)")
}

function test_return_type_mismatch() {
    iface_selftest_expect_error("return-type-mismatch",
        `interface Value {
    function value(self) -> integer,
}

record ValueImpl {
    function value(self) -> string { return "x" }
}

function main() {}
`,
        6, 5,
        "record `ValueImpl` method `value` does not match interface `Value`: return type mismatch (interface expects `integer`, record has `string`)")
    iface_selftest_expect_error("return-type-missing-unit",
        `interface Run {
    function go(self),
}

record RunImpl {
    function go(self) -> integer { return 1 }
}

function main() {}
`,
        6, 5,
        "record `RunImpl` method `go` does not match interface `Run`: return type mismatch (interface expects `unit`, record has `integer`)")
}

function test_nested_type_mismatches() {
    iface_selftest_expect_error("nested-list-mismatch",
        `interface Collector {
    function items(self) -> [integer],
}

record CollectorImpl {
    function items(self) -> [string] { return ["x"] }
}

function main() {}
`,
        6, 5,
        "record `CollectorImpl` method `items` does not match interface `Collector`: return type mismatch (interface expects `[integer]`, record has `[string]`)")
    iface_selftest_expect_error("list-vs-basic-mismatch",
        `interface Collector {
    function items(self) -> [integer],
}

record CollectorImpl {
    function items(self) -> integer { return 1 }
}

function main() {}
`,
        6, 5,
        "record `CollectorImpl` method `items` does not match interface `Collector`: return type mismatch (interface expects `[integer]`, record has `integer`)")
    iface_selftest_expect_error("tuple-mismatch",
        `interface Pairer {
    function pair(self) -> (integer, string),
}

record PairerImpl {
    function pair(self) -> (integer, boolean) { return 1 }
}

function main() {}
`,
        6, 5,
        "record `PairerImpl` method `pair` does not match interface `Pairer`: return type mismatch (interface expects `(integer, string)`, record has `(integer, boolean)`)")
    iface_selftest_expect_error("map-mismatch",
        `interface Bag {
    function items(self) -> {string: integer},
}

record BagImpl {
    function items(self) -> {string: string} { return 1 }
}

function main() {}
`,
        6, 5,
        "record `BagImpl` method `items` does not match interface `Bag`: return type mismatch (interface expects `{{string: integer}}`, record has `{{string: string}}`)")
    iface_selftest_expect_error("function-mismatch",
        `interface Mapper {
    function make(self) -> function(integer) -> string,
}

record MapperImpl {
    function make(self) -> function(integer) -> integer { return 1 }
}

function main() {}
`,
        6, 5,
        "record `MapperImpl` method `make` does not match interface `Mapper`: return type mismatch (interface expects `function(integer -> string)`, record has `function(integer -> integer)`)")
    iface_selftest_expect_error("channel-direction-mismatch",
        `interface Pipe {
    function chan(self) -> Channel<send: integer>,
}

record PipeImpl {
    function chan(self) -> Channel<receive: integer> { return 1 }
}

function main() {}
`,
        6, 5,
        "record `PipeImpl` method `chan` does not match interface `Pipe`: return type mismatch (interface expects `Channel<send: integer>`, record has `Channel<receive: integer>`)")
    iface_selftest_expect_error("named-type-mismatch",
        `interface Boxed {
    function box(self) -> Result<integer, string>,
}

record BoxedImpl {
    function box(self) -> Result<integer, boolean> { return 1 }
}

function main() {}
`,
        6, 5,
        "record `BoxedImpl` method `box` does not match interface `Boxed`: return type mismatch (interface expects `Result<integer, string>`, record has `Result<integer, boolean>`)")
    iface_selftest_expect_error("union-mismatch",
        `interface Mix {
    function mix(self) -> integer | string,
}

record MixImpl {
    function mix(self) -> integer | boolean { return 1 }
}

function main() {}
`,
        6, 5,
        "record `MixImpl` method `mix` does not match interface `Mix`: return type mismatch (interface expects `integer | string`, record has `integer | boolean`)")
}

// ---------------------------------------------------------------- entry point

function main() {
    test_duplicate_interface_name()
    print("ok duplicate interface name")
    test_duplicate_method_name()
    print("ok duplicate method name")
    test_duplicate_type_params()
    print("ok duplicate type params")
    test_duplicate_parameter_name()
    print("ok duplicate parameter name")
    test_self_param_errors()
    print("ok self parameter errors")
    test_valid_interface_accepted()
    print("ok valid interface")
    test_valid_record_impl_accepted()
    print("ok valid record impl")
    test_marker_orphan_and_ignored_records()
    print("ok marker/orphan/ignored records")
    test_conservative_generic_alias_self_any()
    print("ok conservative generic/alias/Self/any")
    test_union_normalization_and_named_match()
    print("ok union normalization/named match")
    test_legacy_program_unaffected()
    print("ok legacy program unaffected")
    test_missing_method()
    print("ok missing method")
    test_parameter_count_mismatch()
    print("ok parameter count mismatch")
    test_receiver_mismatch()
    print("ok receiver mismatch")
    test_receiver_mutability_mismatch()
    print("ok receiver mutability mismatch")
    test_parameter_type_mismatch()
    print("ok parameter type mismatch")
    test_return_type_mismatch()
    print("ok return type mismatch")
    test_nested_type_mismatches()
    print("ok nested type mismatches")
    print("stage1 interface check selftest: all checks passed")
}

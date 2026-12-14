package main

import (
	"go/ast"
	"go/parser"
	"go/token"
	"go/types"
	"strings"
	"testing"
)

func translateSnippet(t *testing.T, goSrcCode string) string {
	t.Helper()
	fset := token.NewFileSet()
	af, err := parser.ParseFile(fset, "sample.go", goSrcCode, parser.ParseComments)
	if err != nil {
		t.Fatalf("parse failed: %v", err)
	}
	info := newEmptyTypesInfo()
	cfg := types.Config{
		Error: func(error) {},
	}
	tpkg, _ := cfg.Check("sample", fset, []*ast.File{af}, info)
	if tpkg == nil {
		tpkg = types.NewPackage("sample", "sample")
	}
	lp := &LoadedPlatformPkg{
		Target:  TargetMatrix[0],
		GoPkg:   "sample",
		Fset:    fset,
		Pkg:     tpkg,
		Info:    info,
		Files:   []LoadedFile{{Name: "sample.go", Syntax: af}},
		GoFiles: map[string]bool{"sample.go": true},
	}
	mod := LowerPackage(&LoadedPackageAll{GoPkg: "sample", Platforms: []*LoadedPlatformPkg{lp}})
	RunPasses(mod)
	return PrintModule(mod)
}

func TestBitwiseArithmeticParenthesization(t *testing.T) {
	out := translateSnippet(t, `package sample
const MaxInt64 = 1<<63 - 1
func f(i, x, MASK, BIAS int) int {
	a := 4 + i>>4
	b := x&MASK - BIAS
	c := a &^ b
	return a + b + c
}`)
	for _, want := range []string{
		"const MAX_INT64 = (1 << 63) - 1",
		"let a = 4 + (i >> 4)",
		"let b = (x & mask) - bias",
		"let c = a & ~b",
	} {
		if !strings.Contains(out, want) {
			t.Errorf("expected %q in output:\n%s", want, out)
		}
	}
}

func TestTuplePerBindingMutability(t *testing.T) {
	out := translateSnippet(t, `package sample
func pair() (int, int) { return 1, 2 }
func f() (int, int) {
	a, b := pair()
	a += 1
	c, d := pair()
	d += 2
	e, g := pair()
	return a + b + c + d + e + g, 0
}`)
	for _, want := range []string{
		"let (mutable a, b) = pair()",
		"let (c, mutable d) = pair()",
		"let (e, g) = pair()",
	} {
		if !strings.Contains(out, want) {
			t.Errorf("expected %q in output:\n%s", want, out)
		}
	}
	if strings.Contains(out, "let mutable (") {
		t.Errorf("unexpected whole-tuple mutability `let mutable (`:\n%s", out)
	}
}

func TestStdlibCorePackages(t *testing.T) {
	goSrc := "../../third_party/reference/go-src/go/src"
	loaders := make([]*PlatformLoader, len(TargetMatrix))
	for i, tgt := range TargetMatrix {
		loaders[i] = NewPlatformLoader(goSrc, tgt)
	}
	loadPkg := func(pkg string) string {
		all := &LoadedPackageAll{GoPkg: pkg}
		for _, ldr := range loaders {
			if lp, err := ldr.LoadPackage(pkg, nil); err == nil && lp != nil {
				all.Platforms = append(all.Platforms, lp)
			}
		}
		mod := LowerPackage(all)
		RunPasses(mod)
		return PrintModule(mod)
	}

	t.Run("cmp", func(t *testing.T) {
		out := loadPkg("cmp")
		for _, want := range []string{
			"function is_nan",
			"let x_nan = is_nan(x)",
			"export function or_else<",
			"T::zero()",
		} {
			if !strings.Contains(out, want) {
				t.Errorf("cmp.x missing %q:\n%s", want, out)
			}
		}
		for _, forbid := range []string{"or_(", "or_ ", "is_na_n", "let mutable x_nan", "extends integer", ": any>"} {
			if strings.Contains(out, forbid) {
				t.Errorf("cmp.x should not contain %q:\n%s", forbid, out)
			}
		}
		if !strings.Contains(out, "interface Ordered = integer") {
			t.Errorf("cmp.x missing clean union interface Ordered:\n%s", out)
		}
	})

	t.Run("io", func(t *testing.T) {
		out := loadPkg("io")
		for _, want := range []string{
			"export interface ReadWriter extends Reader, Writer {}",
			"export interface ReadWriteCloser extends Reader, Writer, Closer {}",
			"export let eof = errors::new(\"EOF\")",
			"eof is the error returned",
			"p.length()",
			"`Reader`",
			"function read(p: [byte]) -> (integer, Error)",
		} {
			if !strings.Contains(out, want) {
				t.Errorf("io.x missing %q", want)
			}
		}
		for _, forbid := range []string{"// union constraint:", "export let mutable eof", "None", "(self"} {
			if strings.Contains(out, forbid) {
				t.Errorf("io.x should not contain %q", forbid)
			}
		}
	})

	t.Run("slices", func(t *testing.T) {
		out := loadPkg("slices")
		for _, want := range []string{
			"export function all<Slice: [E], E>(s: Slice)",
			"for i in 0..<s1.length()",
			"s[i..<i + end].clip()",
			"s[i..]",
			"for v in s {",
			"yield: (E) -> boolean",
			"append_seq(nil",
		} {
			if !strings.Contains(out, want) {
				t.Errorf("slices.x missing %q", want)
			}
		}
		for _, forbid := range []string{"yield_val", "for (_, v) in s {", "<Slice: any", "None", "for i in 0..s1", "; i + end]"} {
			if strings.Contains(out, forbid) {
				t.Errorf("slices.x should not contain %q", forbid)
			}
		}
	})

	t.Run("iter", func(t *testing.T) {
		out := loadPkg("iter")
		for _, want := range []string{
			"import std.unsafe",
			"let v1: V = V::zero()",
			"let ok1: boolean = false",
			"let mutable pull = struct {",
			"(&pull.racer) as unsafe::Pointer",
		} {
			if !strings.Contains(out, want) {
				t.Errorf("iter.x missing %q:\n%s", want, out)
			}
		}
		for _, forbid := range []string{"&pull.racer))", "None", "*mutable unit"} {
			if strings.Contains(out, forbid) {
				t.Errorf("iter.x should not contain %q", forbid)
			}
		}
	})

	t.Run("sync", func(t *testing.T) {
		out := loadPkg("sync")
		for _, want := range []string{
			"import std.internal.sync as internal_sync",
			"import std.sync.atomic as sync_atomic",
			"import std.unsafe",
			"export struct Cond {",
			"struct NoCopy {}",
			"export l: Locker,",
			"type CopyChecker = uintptr",
			"export function (mutable c: &Cond).wait()",
			"function (c: &CopyChecker).check()",
			"export function (&NoCopy).lock()",
			"c as unsafe::Pointer as uintptr",
			"_no_copy: NoCopy,",
			"`Cond.wait`",
			"Cond.wait atomically",
			"tasks",
		} {
			if !strings.Contains(out, want) {
				t.Errorf("sync.x missing %q", want)
			}
		}
		for _, forbid := range []string{"_: NoCopy", "unsafe { *self }", "m: sync::HashTrieMap", "None", "public l: Locker,", "*mutable unit", "(self", "(mutable self"} {
			if strings.Contains(out, forbid) {
				t.Errorf("sync.x should not contain %q", forbid)
			}
		}
	})

	t.Run("context", func(t *testing.T) {
		out := loadPkg("context")
		if !strings.Contains(out, "Channel<struct {}>") {
			t.Errorf("context.x missing `Channel<struct {}>`")
		}
		for _, forbid := range []string{"Channel<{}>", "{} {}", "Channel<record {}>"} {
			if strings.Contains(out, forbid) {
				t.Errorf("context.x should not contain %q", forbid)
			}
		}
	})

	t.Run("os", func(t *testing.T) {
		out := loadPkg("os")
		for _, want := range []string{
			"export alias FileInfo = fs::FileInfo",
			"@target(",
		} {
			if !strings.Contains(out, want) {
				t.Errorf("os.x missing %q", want)
			}
		}
		if strings.Contains(out, "when platform is") {
			t.Errorf("os.x should not contain runtime `when platform is`")
		}
	})

	t.Run("time", func(t *testing.T) {
		out := loadPkg("time")
		if !strings.Contains(out, "export type Duration = int64") {
			t.Errorf("time.x missing `export type Duration = int64`")
		}
	})

	t.Run("strconv", func(t *testing.T) {
		out := loadPkg("strconv")
		for _, want := range []string{
			"import std.internal.strconv as internal_strconv",
			"export const INT_SIZE = internal_strconv::INT_SIZE",
		} {
			if !strings.Contains(out, want) {
				t.Errorf("strconv.x missing %q", want)
			}
		}
		if strings.Contains(out, "= strconv::INT_SIZE") {
			t.Errorf("strconv.x still self-shadows strconv::INT_SIZE")
		}
	})

	t.Run("io_fs", func(t *testing.T) {
		out := loadPkg("io/fs")
		if !strings.Contains(out, "function type()") {
			t.Errorf("io/fs.x DirEntry missing contextual method name `function type()`")
		}
		if strings.Contains(out, "type_val(") {
			t.Errorf("io/fs.x should not contain `type_val(`")
		}
	})

	t.Run("errors", func(t *testing.T) {
		out := loadPkg("errors")
		for _, want := range []string{
			"export function is(err: Error, target: Error) -> boolean",
			"export function as(err: Error, target: any) -> boolean",
			"function is_inner(",
			"function as_inner(",
			"&ErrorString { s: text }",
			"return e.s",
			"interface { function unwrap() -> Error } as x =>",
			"interface { function unwrap() -> [Error] } as x =>",
			"return (**ppe, true)",
		} {
			if !strings.Contains(out, want) {
				t.Errorf("errors.x missing %q:\n%s", want, out)
			}
		}
		for _, forbid := range []string{"is_(", "as_(", "this.", "implement Unwrap =>", "implement {", "trait {", "unsafe { *unsafe {", "None", "(self"} {
			if strings.Contains(out, forbid) {
				t.Errorf("errors.x should not contain %q", forbid)
			}
		}
	})

	t.Run("bufio", func(t *testing.T) {
		out := loadPkg("bufio")
		for _, want := range []string{
			"err_field: Error,",
			"export function (s: &Scanner).err() -> Error",
			"export function (mutable s: &Scanner).scan() -> boolean",
			"::with_length(",
			"[byte]",
			"return token != nil",
			"if token != nil",
		} {
			if !strings.Contains(out, want) {
				t.Errorf("bufio.x missing %q", want)
			}
		}
		for _, forbid := range []string{"this.", "`unsigned 8-bit integer`", "::filled(", "!= []", "None", "(self", "(mutable self"} {
			if strings.Contains(out, forbid) {
				t.Errorf("bufio.x should not contain %q", forbid)
			}
		}
	})

	t.Run("archive_tar", func(t *testing.T) {
		out := loadPkg("archive/tar")
		for _, want := range []string{
			"export function (he: HeaderError).error() -> string",
			"for s in he {",
		} {
			if !strings.Contains(out, want) {
				t.Errorf("archive/tar.x missing %q", want)
			}
		}
	})

	t.Run("generic_instantiation", func(t *testing.T) {
		for _, pkg := range []string{"testing", "encoding/gob", "encoding/json/v2"} {
			out := loadPkg(pkg)
			if strings.Contains(out, "/* unhandled") {
				t.Errorf("%s contains unhandled AST marker", pkg)
			}
		}
		out := loadPkg("testing")
		for _, want := range []string{
			"reflect::type_for<[byte]>()",
			"reflect::type_for<boolean>()",
			"reflect::type_for<integer>()",
		} {
			if !strings.Contains(out, want) {
				t.Errorf("testing.x missing %q", want)
			}
		}
	})
}

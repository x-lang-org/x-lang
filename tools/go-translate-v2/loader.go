package main

import (
	"fmt"
	"go/ast"
	"go/build"
	"go/build/constraint"
	"go/parser"
	"go/token"
	"go/types"
	"io/fs"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
)

type PlatformTarget struct {
	GOOS   string
	GOARCH string
}

var TargetMatrix = []PlatformTarget{
	{GOOS: "linux", GOARCH: "amd64"},
	{GOOS: "windows", GOARCH: "amd64"},
	{GOOS: "darwin", GOARCH: "arm64"},
	{GOOS: "linux", GOARCH: "arm64"},
}

type LoadedFile struct {
	Name      string
	Path      string
	Syntax    *ast.File
	BuildCond string // X `when platform is ...` condition, empty if unconditional
	IsAsmStub bool
}

type LoadedPlatformPkg struct {
	Target  PlatformTarget
	GoPkg   string
	Fset    *token.FileSet
	Pkg     *types.Package
	Info    *types.Info
	Files   []LoadedFile
	GoFiles map[string]bool // filename -> included on this platform
	AsmCnt  int
}

type LoadedPackageAll struct {
	GoPkg     string
	Platforms []*LoadedPlatformPkg // ordered matching TargetMatrix
}

type cacheEntry struct {
	once sync.Once
	pkg  *types.Package
	lpkg *LoadedPlatformPkg
	err  error
}

type PlatformLoader struct {
	goSrc  string
	goRoot string
	target PlatformTarget

	mu    sync.Mutex
	cache map[string]*cacheEntry
}

func NewPlatformLoader(goSrc string, target PlatformTarget) *PlatformLoader {
	absSrc, _ := filepath.Abs(goSrc)
	goRoot := filepath.Dir(absSrc)
	return &PlatformLoader{
		goSrc:  absSrc,
		goRoot: goRoot,
		target: target,
		cache:  make(map[string]*cacheEntry),
	}
}

func (l *PlatformLoader) getEntry(pkgPath string) *cacheEntry {
	l.mu.Lock()
	defer l.mu.Unlock()
	e, ok := l.cache[pkgPath]
	if !ok {
		e = &cacheEntry{}
		l.cache[pkgPath] = e
	}
	return e
}

// Import implements types.Importer (and types.ImporterFrom via stack-safe resolution).
func (l *PlatformLoader) Import(pkgPath string) (*types.Package, error) {
	if pkgPath == "unsafe" {
		return types.Unsafe, nil
	}
	if pkgPath == "C" {
		return types.NewPackage("C", "C"), nil
	}
	lp, err := l.LoadPackage(pkgPath, nil)
	if err != nil {
		// Return an empty fallback package instead of hard-failing dependent packages
		return types.NewPackage(pkgPath, filepath.Base(pkgPath)), nil
	}
	return lp.Pkg, nil
}

type chainImporter struct {
	loader *PlatformLoader
	stack  map[string]bool
}

func (c *chainImporter) Import(pkgPath string) (*types.Package, error) {
	if pkgPath == "unsafe" {
		return types.Unsafe, nil
	}
	if pkgPath == "C" {
		return types.NewPackage("C", "C"), nil
	}
	if c.stack[pkgPath] {
		return nil, fmt.Errorf("import cycle involving %s", pkgPath)
	}
	lp, err := c.loader.LoadPackage(pkgPath, c.stack)
	if err != nil || lp == nil || lp.Pkg == nil {
		return types.NewPackage(pkgPath, filepath.Base(pkgPath)), nil
	}
	return lp.Pkg, nil
}

func (l *PlatformLoader) LoadPackage(pkgPath string, parentStack map[string]bool) (*LoadedPlatformPkg, error) {
	e := l.getEntry(pkgPath)
	e.once.Do(func() {
		stack := make(map[string]bool, len(parentStack)+1)
		for k, v := range parentStack {
			stack[k] = v
		}
		stack[pkgPath] = true
		e.lpkg, e.err = l.loadUncached(pkgPath, stack)
		if e.lpkg != nil {
			e.pkg = e.lpkg.Pkg
		}
	})
	return e.lpkg, e.err
}

func (l *PlatformLoader) findPkgDir(pkgPath string) string {
	p1 := filepath.Join(l.goSrc, filepath.FromSlash(pkgPath))
	if info, err := os.Stat(p1); err == nil && info.IsDir() {
		return p1
	}
	p2 := filepath.Join(l.goSrc, "vendor", filepath.FromSlash(pkgPath))
	if info, err := os.Stat(p2); err == nil && info.IsDir() {
		return p2
	}
	return ""
}

func (l *PlatformLoader) loadUncached(pkgPath string, stack map[string]bool) (*LoadedPlatformPkg, error) {
	pkgDir := l.findPkgDir(pkgPath)
	if pkgDir == "" {
		return nil, fmt.Errorf("package directory not found: %s", pkgPath)
	}

	ctx := build.Default
	ctx.GOROOT = l.goRoot
	ctx.GOPATH = ""
	ctx.GOOS = l.target.GOOS
	ctx.GOARCH = l.target.GOARCH
	ctx.CgoEnabled = false
	ctx.BuildTags = []string{"purego"}
	ctx.Compiler = "gc"

	var bpkg *build.Package
	var err error
	if strings.HasPrefix(pkgPath, "golang.org/") {
		bpkg, err = ctx.ImportDir(pkgDir, 0)
	} else {
		bpkg, err = ctx.Import(pkgPath, l.goSrc, 0)
	}

	var goFileNames []string
	var asmCount int
	if err == nil && bpkg != nil {
		goFileNames = append(goFileNames, bpkg.GoFiles...)
		asmCount = len(bpkg.SFiles)
	} else {
		// Fallback: gather non-test *.go files without //go:build ignore
		entries, rerr := os.ReadDir(pkgDir)
		if rerr != nil {
			return nil, rerr
		}
		for _, ent := range entries {
			if ent.IsDir() {
				continue
			}
			name := ent.Name()
			if strings.HasSuffix(name, ".s") {
				asmCount++
				continue
			}
			if !strings.HasSuffix(name, ".go") || strings.HasSuffix(name, "_test.go") {
				continue
			}
			if ok, _ := ctx.MatchFile(pkgDir, name); ok {
				goFileNames = append(goFileNames, name)
			}
		}
		sort.Strings(goFileNames)
	}

	fset := token.NewFileSet()
	var astFiles []*ast.File
	var loaded []LoadedFile
	fileSet := make(map[string]bool)

	for _, fname := range goFileNames {
		full := filepath.Join(pkgDir, fname)
		af, perr := parser.ParseFile(fset, full, nil, parser.ParseComments)
		if perr != nil {
			continue
		}
		cond := extractFileCondition(full, fname)
		astFiles = append(astFiles, af)
		loaded = append(loaded, LoadedFile{
			Name:      fname,
			Path:      full,
			Syntax:    af,
			BuildCond: cond,
		})
		fileSet[fname] = true
	}

	// Inject synthetic generated files missing from unbuilt go-src tarball.
	if synthName, synthSrc := syntheticGeneratedFile(pkgPath, pkgDir); synthName != "" {
		af, perr := parser.ParseFile(fset, filepath.Join(pkgDir, synthName), synthSrc, parser.ParseComments)
		if perr == nil {
			astFiles = append(astFiles, af)
			loaded = append(loaded, LoadedFile{
				Name:   synthName,
				Path:   filepath.Join(pkgDir, synthName),
				Syntax: af,
			})
			fileSet[synthName] = true
		}
	}

	if len(astFiles) == 0 {
		pkgName := filepath.Base(pkgPath)
		return &LoadedPlatformPkg{
			Target:  l.target,
			GoPkg:   pkgPath,
			Fset:    fset,
			Pkg:     types.NewPackage(pkgPath, pkgName),
			Info:    newEmptyTypesInfo(),
			Files:   nil,
			GoFiles: fileSet,
			AsmCnt:  asmCount,
		}, nil
	}

	info := newEmptyTypesInfo()
	cfg := types.Config{
		Importer:    &chainImporter{loader: l, stack: stack},
		FakeImportC: true,
		Error:       func(error) {},
	}
	tpkg, _ := cfg.Check(pkgPath, fset, astFiles, info)
	if tpkg == nil {
		tpkg = types.NewPackage(pkgPath, astFiles[0].Name.Name)
	}

	return &LoadedPlatformPkg{
		Target:  l.target,
		GoPkg:   pkgPath,
		Fset:    fset,
		Pkg:     tpkg,
		Info:    info,
		Files:   loaded,
		GoFiles: fileSet,
		AsmCnt:  asmCount,
	}, nil
}

func newEmptyTypesInfo() *types.Info {
	return &types.Info{
		Types:      make(map[ast.Expr]types.TypeAndValue),
		Defs:       make(map[*ast.Ident]types.Object),
		Uses:       make(map[*ast.Ident]types.Object),
		Selections: make(map[*ast.SelectorExpr]*types.Selection),
		Implicits:  make(map[ast.Node]types.Object),
		Scopes:     make(map[ast.Node]*types.Scope),
		Instances:  make(map[*ast.Ident]types.Instance),
	}
}

func syntheticGeneratedFile(pkgPath, pkgDir string) (string, string) {
	switch pkgPath {
	case "internal/buildcfg":
		if _, err := os.Stat(filepath.Join(pkgDir, "zbootstrap.go")); os.IsNotExist(err) {
			return "zbootstrap.go", `package buildcfg

import "runtime"

const DefaultGO386 = "sse2"
const DefaultGOAMD64 = "v1"
const DefaultGOARM = "7"
const DefaultGOARM64 = "v8.0"
const DefaultGOMIPS = "hardfloat"
const DefaultGOMIPS64 = "hardfloat"
const DefaultGOPPC64 = "power8"
const DefaultGORISCV64 = "rva20u64"
const defaultGOEXPERIMENT = ""
const defaultGO_EXTLINK_ENABLED = ""
const defaultGO_LDSO = ""
const version = "go1.27.5"
const defaultGOOS = runtime.GOOS
const defaultGOARCH = runtime.GOARCH
const DefaultGOFIPS140 = "off"
const DefaultCGO_ENABLED = ""
`
		}
	case "time/tzdata":
		if _, err := os.Stat(filepath.Join(pkgDir, "zzipdata.go")); os.IsNotExist(err) {
			return "zzipdata.go", `package tzdata

const zipdata = ""
`
		}
	}
	return "", ""
}

// DiscoverPackages lists all Go standard-library and vendor packages under goSrc.
func DiscoverPackages(goSrc string) ([]string, error) {
	absSrc, err := filepath.Abs(goSrc)
	if err != nil {
		return nil, err
	}
	seen := make(map[string]bool)
	err = filepath.WalkDir(absSrc, func(p string, d fs.DirEntry, werr error) error {
		if werr != nil {
			return werr
		}
		if d.IsDir() {
			name := d.Name()
			if name == "testdata" || name == "cmd" || name == ".git" {
				return filepath.SkipDir
			}
			return nil
		}
		name := d.Name()
		if !strings.HasSuffix(name, ".go") || strings.HasSuffix(name, "_test.go") {
			return nil
		}
		dir := filepath.Dir(p)
		if dir == absSrc {
			return nil
		}
		rel, rerr := filepath.Rel(absSrc, dir)
		if rerr != nil {
			return nil
		}
		rel = filepath.ToSlash(rel)
		if rel == "vendor" || strings.HasPrefix(rel, "vendor/cmd/") {
			return nil
		}
		rel = strings.TrimPrefix(rel, "vendor/")
		if isIgnoredFile(p) {
			return nil
		}
		seen[rel] = true
		return nil
	})
	if err != nil {
		return nil, err
	}
	out := make([]string, 0, len(seen))
	for k := range seen {
		out = append(out, k)
	}
	sort.Strings(out)
	return out, nil
}

func isIgnoredFile(path string) bool {
	data, err := os.ReadFile(path)
	if err != nil {
		return false
	}
	head := string(data)
	if len(head) > 1024 {
		head = head[:1024]
	}
	for _, line := range strings.Split(head, "\n") {
		trim := strings.TrimSpace(line)
		if trim == "//go:build ignore" || trim == "// +build ignore" {
			return true
		}
	}
	return false
}

var knownOS = map[string]bool{
	"aix": true, "android": true, "darwin": true, "dragonfly": true,
	"freebsd": true, "illumos": true, "ios": true, "js": true,
	"linux": true, "netbsd": true, "openbsd": true, "plan9": true,
	"solaris": true, "wasip1": true, "windows": true, "unix": true,
}

var knownArch = map[string]bool{
	"386": true, "amd64": true, "arm": true, "arm64": true,
	"loong64": true, "mips": true, "mips64": true, "mips64le": true,
	"mipsle": true, "ppc64": true, "ppc64le": true, "riscv64": true,
	"s390x": true, "wasm": true,
}

func extractFileCondition(filePath, fileName string) string {
	data, err := os.ReadFile(filePath)
	if err != nil {
		return ""
	}
	head := string(data)
	if len(head) > 2048 {
		head = head[:2048]
	}
	var condExpr constraint.Expr
	for _, line := range strings.Split(head, "\n") {
		trim := strings.TrimSpace(line)
		if strings.HasPrefix(trim, "package ") {
			break
		}
		if constraint.IsGoBuild(trim) {
			if expr, perr := constraint.Parse(trim); perr == nil {
				condExpr = expr
				break
			}
		}
	}

	var parts []string
	if condExpr != nil {
		if s := renderConstraint(condExpr); s != "" {
			parts = append(parts, s)
		}
	}

	// Also inspect filename suffixes like foo_windows_amd64.go or foo_unix.go
	base := strings.TrimSuffix(fileName, ".go")
	segs := strings.Split(base, "_")
	var fnOS, fnArch string
	if len(segs) >= 2 {
		last := segs[len(segs)-1]
		prev := segs[len(segs)-2]
		if knownArch[last] {
			fnArch = last
			if knownOS[prev] {
				fnOS = prev
			}
		} else if knownOS[last] {
			fnOS = last
		}
	}
	if len(parts) == 0 {
		var fnParts []string
		if fnOS != "" {
			fnParts = append(fnParts, "platform is "+fnOS)
		}
		if fnArch != "" {
			fnParts = append(fnParts, "architecture is "+fnArch)
		}
		return strings.Join(fnParts, " and ")
	}
	return strings.Join(parts, " and ")
}

func renderConstraint(expr constraint.Expr) string {
	switch e := expr.(type) {
	case *constraint.TagExpr:
		t := e.Tag
		if knownOS[t] {
			return "platform is " + t
		}
		if knownArch[t] {
			return "architecture is " + t
		}
		return SafeVarName(t)
	case *constraint.NotExpr:
		inner := renderConstraint(e.X)
		if inner == "" {
			return ""
		}
		if _, isTag := e.X.(*constraint.TagExpr); isTag {
			return "not " + inner
		}
		return "not (" + inner + ")"
	case *constraint.AndExpr:
		l := renderConstraint(e.X)
		r := renderConstraint(e.Y)
		if l == "" {
			return r
		}
		if r == "" {
			return l
		}
		if _, isOr := e.X.(*constraint.OrExpr); isOr {
			l = "(" + l + ")"
		}
		if _, isOr := e.Y.(*constraint.OrExpr); isOr {
			r = "(" + r + ")"
		}
		return l + " and " + r
	case *constraint.OrExpr:
		l := renderConstraint(e.X)
		r := renderConstraint(e.Y)
		if l == "" {
			return r
		}
		if r == "" {
			return l
		}
		return l + " or " + r
	default:
		return ""
	}
}

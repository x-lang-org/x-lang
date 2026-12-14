package main

import (
	"fmt"
	"go/ast"
	"go/constant"
	"go/token"
	"go/types"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
)

type lowerCtx struct {
	pkgPath      string
	lpkg         *LoadedPlatformPkg
	info         *types.Info
	fset         *token.FileSet
	pkgAliases   map[string]string        // Go *types.Package.Path() -> X qualifier alias
	usedImports  map[string]bool          // Go pkg path -> true if referenced
	fieldRenames map[types.Object]string  // colliding private struct field -> renamed X field
	declRenames  map[types.Object]string  // exported vs unexported top-level/method collision -> renamed unexported symbol
	pkgMutated   map[types.Object]bool    // package-level mutations across all files in current platform package
	mutatedObjs  map[types.Object]bool    // objects mutated in current/enclosing scope
	namedRets    []namedReturnInfo        // active named returns of enclosing function
	retTypes     []types.Type             // all return Go types (named or unnamed) of enclosing function
	localTypes   map[types.Object]XType   // optional cache
	cond         string
}

type namedReturnInfo struct {
	obj    *types.Var
	name   string
	typ    XType
	goType types.Type
}

func LowerPackage(all *LoadedPackageAll) *Module {
	if len(all.Platforms) == 0 {
		return &Module{Name: ModuleName(all.GoPkg), GoPkg: all.GoPkg}
	}
	primary := all.Platforms[0]
	mod := &Module{
		Name:        ModuleName(all.GoPkg),
		GoPkg:       all.GoPkg,
		PlatformCnt: 0,
		AsmCount:    primary.AsmCnt,
	}

	// Collect all unique files across the 4-platform matrix, preserving deterministic order.
	type fileEntry struct {
		name      string
		platforms []*LoadedPlatformPkg
		files     []LoadedFile
	}
	fileMap := make(map[string]*fileEntry)
	var fileOrder []string

	for _, p := range all.Platforms {
		for _, lf := range p.Files {
			fe, ok := fileMap[lf.Name]
			if !ok {
				fe = &fileEntry{name: lf.Name}
				fileMap[lf.Name] = fe
				fileOrder = append(fileOrder, lf.Name)
			}
			fe.platforms = append(fe.platforms, p)
			fe.files = append(fe.files, lf)
		}
	}
	sort.Strings(fileOrder)

	// Build unified package alias map across all platforms.
	pkgAliases := buildPkgAliases(all)
	usedImports := make(map[string]bool)
	pkgMutCache := make(map[*LoadedPlatformPkg]map[types.Object]bool)
	getPkgMut := func(lp *LoadedPlatformPkg) map[types.Object]bool {
		if m, ok := pkgMutCache[lp]; ok {
			return m
		}
		m := collectPkgMutatedObjects(lp)
		pkgMutCache[lp] = m
		return m
	}

	// Lower common files (present in all 4 platforms) once using primary platform's types.Info.
	// Lower platform-specific files under their respective platform's types.Info and wrap in PlatformBlock.
	numTargets := len(all.Platforms)
	platformBuckets := make(map[string][]Decl)
	var condOrder []string

	for _, fname := range fileOrder {
		fe := fileMap[fname]
		if len(fe.platforms) == numTargets {
			// Unconditional file
			ctx := newLowerCtx(all.GoPkg, fe.platforms[0], pkgAliases, usedImports, getPkgMut(fe.platforms[0]))
			decls := ctx.lowerFile(fe.files[0])
			mod.Decls = append(mod.Decls, decls...)
		} else {
			// Platform-conditional file: lower with the first matching platform's types.Info
			p0 := fe.platforms[0]
			f0 := fe.files[0]
			cond := f0.BuildCond
			if cond == "" {
				cond = inferCondFromPlatforms(fe.platforms)
			}
			ctx := newLowerCtx(all.GoPkg, p0, pkgAliases, usedImports, getPkgMut(p0))
			decls := ctx.lowerFile(f0)
			if len(decls) == 0 {
				continue
			}
			if _, exists := platformBuckets[cond]; !exists {
				condOrder = append(condOrder, cond)
			}
			platformBuckets[cond] = append(platformBuckets[cond], decls...)
		}
	}

	for _, cond := range condOrder {
		decls := platformBuckets[cond]
		if len(decls) > 0 {
			mod.PlatformCnt++
			mod.Decls = append(mod.Decls, &PlatformBlock{
				Condition: cond,
				Decls:     decls,
			})
		}
	}

	// Emit sorted imports for all referenced Go packages, preserving explicit aliases when needed.
	var imps []ImportSpec
	for p := range usedImports {
		if p == "" || p == all.GoPkg || p == "C" {
			continue
		}
		modPath := ModuleName(p)
		rawLast := modPath[strings.LastIndex(modPath, ".")+1:]
		alias := pkgAliases[p]
		if alias == rawLast {
			alias = ""
		}
		imps = append(imps, ImportSpec{Path: modPath, Alias: alias})
	}
	sort.Slice(imps, func(i, j int) bool {
		return imps[i].Path < imps[j].Path
	})
	mod.Imports = imps
	mod.DeclCount = countDecls(mod.Decls)
	return mod
}

func collectPkgMutatedObjects(lp *LoadedPlatformPkg) map[types.Object]bool {
	out := make(map[types.Object]bool)
	if lp == nil {
		return out
	}
	for _, lf := range lp.Files {
		if lf.Syntax == nil {
			continue
		}
		for obj := range collectMutatedObjects(lf.Syntax, lp.Info) {
			out[obj] = true
		}
	}
	return out
}

func countDecls(decls []Decl) int {
	n := 0
	for _, d := range decls {
		switch dt := d.(type) {
		case *PlatformBlock:
			n += countDecls(dt.Decls)
		case *CommentDecl:
			// comments don't count as declarations
		default:
			n++
		}
	}
	return n
}

func inferCondFromPlatforms(ps []*LoadedPlatformPkg) string {
	var parts []string
	for _, p := range ps {
		parts = append(parts, "(platform is "+p.Target.GOOS+" and architecture is "+p.Target.GOARCH+")")
	}
	return strings.Join(parts, " or ")
}

func buildPkgAliases(all *LoadedPackageAll) map[string]string {
	aliases := make(map[string]string)
	used := make(map[string]bool)
	selfAlias := DefaultPkgAlias(all.GoPkg)
	if selfAlias != "" {
		used[selfAlias] = true
	}

	var paths []string
	seen := make(map[string]bool)
	for _, p := range all.Platforms {
		for _, imp := range p.Pkg.Imports() {
			if !seen[imp.Path()] {
				seen[imp.Path()] = true
				paths = append(paths, imp.Path())
			}
		}
		for _, f := range p.Files {
			for _, imp := range f.Syntax.Imports {
				raw := strings.Trim(imp.Path.Value, `"`)
				if !seen[raw] {
					seen[raw] = true
					paths = append(paths, raw)
				}
			}
		}
	}
	sort.Strings(paths)

	aliasCount := make(map[string]int)
	for _, p := range paths {
		if p == "C" || p == all.GoPkg {
			continue
		}
		aliasCount[DefaultPkgAlias(p)]++
	}

	for _, p := range paths {
		if p == "C" || p == all.GoPkg {
			continue
		}
		cand := DefaultPkgAlias(p)
		if cand == selfAlias || aliasCount[cand] > 1 || used[cand] {
			trimmed := strings.TrimPrefix(p, "golang.org/x/")
			parts := strings.Split(trimmed, "/")
			if len(parts) >= 2 {
				twoSeg := sanitizeAlias(parts[len(parts)-2] + "_" + parts[len(parts)-1])
				if !used[twoSeg] {
					cand = twoSeg
				} else {
					cand = sanitizeAlias(strings.ReplaceAll(trimmed, "/", "_"))
				}
			} else {
				cand = sanitizeAlias(strings.ReplaceAll(trimmed, "/", "_"))
			}
			for used[cand] {
				cand += "_pkg"
			}
		}
		used[cand] = true
		aliases[p] = cand
	}
	return aliases
}

func newLowerCtx(pkgPath string, lp *LoadedPlatformPkg, pkgAliases map[string]string, usedImports map[string]bool, pkgMutated map[types.Object]bool) *lowerCtx {
	ctx := &lowerCtx{
		pkgPath:      pkgPath,
		lpkg:         lp,
		info:         lp.Info,
		fset:         lp.Fset,
		pkgAliases:   pkgAliases,
		usedImports:  usedImports,
		fieldRenames: computeFieldRenames(lp),
		declRenames:  computeDeclRenames(lp),
		pkgMutated:   pkgMutated,
		mutatedObjs:  make(map[types.Object]bool),
		localTypes:   make(map[types.Object]XType),
	}
	return ctx
}

// computeDeclRenames resolves case-insensitive X collisions between exported and unexported
// package-level declarations (e.g. errors.Is vs errors.is) and methods on the same receiver
// (e.g. strings.Builder.Grow vs strings.Builder.grow).
func computeDeclRenames(lp *LoadedPlatformPkg) map[types.Object]string {
	renames := make(map[types.Object]string)
	if lp == nil || lp.Pkg == nil || lp.Pkg.Scope() == nil {
		return renames
	}
	scope := lp.Pkg.Scope()

	// 1. Package-level declarations (funcs, vars, consts, types)
	byXName := make(map[string][]types.Object)
	for _, name := range scope.Names() {
		obj := scope.Lookup(name)
		var xname string
		switch obj.(type) {
		case *types.TypeName:
			xname = SafeTypeName(obj.Name())
		case *types.Const:
			xname = SafeConstName(obj.Name())
		default:
			xname = SafeVarName(obj.Name())
		}
		byXName[xname] = append(byXName[xname], obj)
	}
	for xname, objs := range byXName {
		if len(objs) <= 1 {
			continue
		}
		// Keep exported first; rename unexported or subsequent duplicates
		sort.Slice(objs, func(i, j int) bool {
			if objs[i].Exported() != objs[j].Exported() {
				return objs[i].Exported()
			}
			return objs[i].Name() < objs[j].Name()
		})
		for idx := 1; idx < len(objs); idx++ {
			suf := "_inner"
			if idx > 1 {
				suf = fmt.Sprintf("_inner_%d", idx)
			}
			renames[objs[idx]] = xname + suf
		}
	}

	// 2. Methods on each named type in the package
	for _, name := range scope.Names() {
		tn, ok := scope.Lookup(name).(*types.TypeName)
		if !ok || tn.IsAlias() {
			continue
		}
		named, ok := tn.Type().(*types.Named)
		if !ok {
			continue
		}
		mByXName := make(map[string][]*types.Func)
		seenMethod := make(map[types.Object]bool)
		for i := 0; i < named.NumMethods(); i++ {
			m := named.Method(i)
			if seenMethod[m] {
				continue
			}
			seenMethod[m] = true
			xm := SafeMemberName(m.Name())
			mByXName[xm] = append(mByXName[xm], m)
		}
		for xm, ms := range mByXName {
			if len(ms) <= 1 {
				continue
			}
			sort.Slice(ms, func(i, j int) bool {
				if ms[i].Exported() != ms[j].Exported() {
					return ms[i].Exported()
				}
				return ms[i].Name() < ms[j].Name()
			})
			for idx := 1; idx < len(ms); idx++ {
				suf := "_inner"
				if idx > 1 {
					suf = fmt.Sprintf("_inner_%d", idx)
				}
				renames[ms[idx]] = xm + suf
			}
		}
	}
	return renames
}

func (c *lowerCtx) declXName(obj types.Object, fallback string, kind string) string {
	if obj != nil {
		if r, ok := c.declRenames[obj]; ok {
			return r
		}
	}
	switch kind {
	case "type":
		return SafeTypeName(fallback)
	case "const":
		return SafeConstName(fallback)
	case "method":
		return SafeMemberName(fallback)
	default:
		return SafeVarName(fallback)
	}
}

// computeFieldRenames detects structs where a field's snake_case name collides with a method's snake_case name.
// When a collision exists, the private field is renamed (e.g. Scanner.err -> err_field) so fields and methods never collide.
func computeFieldRenames(lp *LoadedPlatformPkg) map[types.Object]string {
	renames := make(map[types.Object]string)
	if lp == nil || lp.Pkg == nil || lp.Pkg.Scope() == nil {
		return renames
	}
	scope := lp.Pkg.Scope()
	for _, name := range scope.Names() {
		obj := scope.Lookup(name)
		tn, ok := obj.(*types.TypeName)
		if !ok || tn.IsAlias() {
			continue
		}
		named, ok := tn.Type().(*types.Named)
		if !ok {
			continue
		}
		st, ok := named.Underlying().(*types.Struct)
		if !ok {
			continue
		}
		methods := make(map[string]bool)
		for _, mset := range []*types.MethodSet{
			types.NewMethodSet(named),
			types.NewMethodSet(types.NewPointer(named)),
		} {
			for i := 0; i < mset.Len(); i++ {
				m := mset.At(i).Obj()
				methods[SafeMemberName(m.Name())] = true
			}
		}
		usedFields := make(map[string]bool)
		for i := 0; i < st.NumFields(); i++ {
			f := st.Field(i)
			usedFields[SafeMemberName(f.Name())] = true
		}
		for i := 0; i < st.NumFields(); i++ {
			f := st.Field(i)
			if f.Embedded() {
				continue
			}
			xf := SafeMemberName(f.Name())
			if methods[xf] && !f.Exported() {
				cand := xf + "_field"
				for methods[cand] || usedFields[cand] {
					cand += "_val"
				}
				usedFields[cand] = true
				renames[f] = cand
			}
		}
	}
	return renames
}

func (c *lowerCtx) fieldXName(fieldObj types.Object, fallbackName string) string {
	if fieldObj != nil {
		if renamed, ok := c.fieldRenames[fieldObj]; ok {
			return renamed
		}
		return SafeMemberName(fieldObj.Name())
	}
	return SafeMemberName(fallbackName)
}

func (c *lowerCtx) lowerFile(lf LoadedFile) []Decl {
	var decls []Decl
	if lf.Syntax == nil {
		return decls
	}
	for _, d := range lf.Syntax.Decls {
		switch gd := d.(type) {
		case *ast.GenDecl:
			decls = append(decls, c.lowerGenDecl(gd)...)
		case *ast.FuncDecl:
			if fd := c.lowerFuncDecl(gd); fd != nil {
				decls = append(decls, fd)
			}
		}
	}
	return decls
}

func (c *lowerCtx) docLines(cg *ast.CommentGroup) []string {
	if cg == nil {
		return nil
	}
	var out []string
	for _, cm := range cg.List {
		t := strings.TrimSpace(cm.Text)
		if strings.HasPrefix(t, "/*") {
			t = strings.TrimPrefix(t, "/*")
			t = strings.TrimSuffix(t, "*/")
			for _, line := range strings.Split(t, "\n") {
				ln := strings.TrimSpace(line)
				ln = strings.TrimPrefix(ln, "*")
				ln = strings.TrimSpace(ln)
				if ln != "" {
					out = append(out, ln)
				}
			}
			continue
		}
		t = strings.TrimPrefix(t, "//")
		t = strings.TrimSpace(t)
		if t != "" {
			out = append(out, t)
		}
	}
	return out
}

func (c *lowerCtx) lowerGenDecl(gd *ast.GenDecl) []Decl {
	var decls []Decl
	switch gd.Tok {
	case token.TYPE:
		for _, sp := range gd.Specs {
			ts := sp.(*ast.TypeSpec)
			doc := c.docLines(ts.Doc)
			if len(doc) == 0 && len(gd.Specs) == 1 {
				doc = c.docLines(gd.Doc)
			}
			if d := c.lowerTypeSpec(ts, doc); d != nil {
				decls = append(decls, d)
				if _, isStruct := ts.Type.(*ast.StructType); isStruct {
					decls = append(decls, c.lowerPromotedMethods(ts)...)
				}
			}
		}
	case token.CONST:
		var lastExprs []ast.Expr
		var lastType ast.Expr
		for _, sp := range gd.Specs {
			vs := sp.(*ast.ValueSpec)
			if len(vs.Values) > 0 {
				lastExprs = vs.Values
				lastType = vs.Type
			}
			doc := c.docLines(vs.Doc)
			if len(doc) == 0 && len(gd.Specs) == 1 {
				doc = c.docLines(gd.Doc)
			}
			for i, id := range vs.Names {
				if id.Name == "_" {
					continue
				}
				var valExpr ast.Expr
				if i < len(vs.Values) {
					valExpr = vs.Values[i]
				} else if len(vs.Values) == 0 && i < len(lastExprs) {
					valExpr = lastExprs[i]
				}
				tyNode := vs.Type
				if tyNode == nil && len(vs.Values) == 0 {
					tyNode = lastType
				}
				decls = append(decls, c.lowerConstSpec(id, tyNode, valExpr, doc))
				doc = nil
			}
		}
	case token.VAR:
		for _, sp := range gd.Specs {
			vs := sp.(*ast.ValueSpec)
			doc := c.docLines(vs.Doc)
			if len(doc) == 0 && len(gd.Specs) == 1 {
				doc = c.docLines(gd.Doc)
			}
			decls = append(decls, c.lowerTopVarSpec(vs, doc)...)
		}
	}
	return decls
}

func (c *lowerCtx) lowerTypeSpec(ts *ast.TypeSpec, doc []string) Decl {
	name := c.declXName(c.info.Defs[ts.Name], ts.Name.Name, "type")
	exported := ast.IsExported(ts.Name.Name)
	tparams := c.lowerTypeParams(ts.TypeParams)
	doc = c.cleanDocLines(doc, ts.Name.Name, name)

	switch ut := ts.Type.(type) {
	case *ast.StructType:
		return &RecordDecl{
			Exported:   exported,
			Name:       name,
			TypeParams: tparams,
			Fields:     c.lowerStructFields(ut),
			Doc:        doc,
		}
	case *ast.InterfaceType:
		methods, superTraits, unionTypes := c.lowerInterfaceType(ut)
		return &TraitDecl{
			Exported:    exported,
			Name:        name,
			TypeParams:  tparams,
			SuperTraits: superTraits,
			UnionTypes:  unionTypes,
			Methods:     methods,
			Doc:         doc,
		}
	default:
		target := c.lowerTypeExpr(ts.Type)
		return &TypeAliasDecl{
			Exported:   exported,
			Name:       name,
			TypeParams: tparams,
			Target:     target,
			IsNewtype:  !ts.Assign.IsValid(),
			Doc:        doc,
		}
	}
}

func (c *lowerCtx) lowerTypeParams(fl *ast.FieldList) []TypeParam {
	if fl == nil {
		return nil
	}
	var out []TypeParam
	for _, f := range fl.List {
		constr := ""
		if f.Type != nil {
			constr = printType(c.lowerTypeExpr(f.Type))
			if constr == "any" {
				constr = ""
			}
		}
		for _, id := range f.Names {
			out = append(out, TypeParam{
				Name:       SafeTypeName(id.Name),
				Constraint: constr,
			})
		}
	}
	return out
}

func blankFieldName(ft XType, idx int) string {
	if nt, ok := ft.(*NamedType); ok && nt.Name != "" {
		base := "_" + ToSnake(nt.Name)
		if idx > 0 {
			return fmt.Sprintf("%s_%d", base, idx)
		}
		return base
	}
	return fmt.Sprintf("_pad%d", idx)
}

func (c *lowerCtx) lowerStructFields(st *ast.StructType) []RecordField {
	if st.Fields == nil {
		return nil
	}
	var out []RecordField
	blankIdx := 0
	for _, f := range st.Fields.List {
		ft := c.lowerTypeExpr(f.Type)
		if len(f.Names) == 0 {
			// Embedded field: give it the embedded type's snake_case name
			embName := embeddedFieldName(f.Type)
			out = append(out, RecordField{
				Exported: ast.IsExported(embName),
				Name:     SafeMemberName(embName),
				Type:     ft,
			})
			continue
		}
		for _, id := range f.Names {
			if id.Name == "_" {
				out = append(out, RecordField{
					Exported: false,
					Name:     blankFieldName(ft, blankIdx),
					Type:     ft,
				})
				blankIdx++
				continue
			}
			obj := c.info.Defs[id]
			out = append(out, RecordField{
				Exported: ast.IsExported(id.Name),
				Name:     c.fieldXName(obj, id.Name),
				Type:     ft,
			})
		}
	}
	return out
}

func embeddedFieldName(expr ast.Expr) string {
	switch e := expr.(type) {
	case *ast.StarExpr:
		return embeddedFieldName(e.X)
	case *ast.Ident:
		return e.Name
	case *ast.SelectorExpr:
		return e.Sel.Name
	case *ast.IndexExpr:
		return embeddedFieldName(e.X)
	case *ast.IndexListExpr:
		return embeddedFieldName(e.X)
	default:
		return "embedded"
	}
}

func rightmostIdent(expr ast.Expr) *ast.Ident {
	switch e := expr.(type) {
	case *ast.StarExpr:
		return rightmostIdent(e.X)
	case *ast.Ident:
		return e
	case *ast.SelectorExpr:
		return e.Sel
	default:
		return nil
	}
}

func (c *lowerCtx) lowerInterfaceType(it *ast.InterfaceType) ([]TraitMethod, []XType, []XType) {
	if it.Methods == nil {
		return nil, nil, nil
	}
	var methods []TraitMethod
	var supers []XType
	var unions []XType
	for _, m := range it.Methods.List {
		if len(m.Names) == 0 {
			switch mt := m.Type.(type) {
			case *ast.BinaryExpr:
				if mt.Op == token.OR {
					unions = append(unions, c.collectUnionTypes(mt)...)
					continue
				}
			case *ast.UnaryExpr:
				if mt.Op == token.TILDE {
					unions = append(unions, c.collectUnionTypes(mt)...)
					continue
				}
			}
			if gt := c.typeOf(m.Type); gt != nil {
				if _, isIface := gt.Underlying().(*types.Interface); isIface {
					supers = append(supers, c.lowerTypeExpr(m.Type))
					continue
				}
				unions = append(unions, c.lowerTypeExpr(m.Type))
				continue
			}
			switch m.Type.(type) {
			case *ast.Ident, *ast.SelectorExpr, *ast.IndexExpr, *ast.IndexListExpr:
				supers = append(supers, c.lowerTypeExpr(m.Type))
			default:
				unions = append(unions, c.collectUnionTypes(m.Type)...)
			}
			continue
		}
		ft, ok := m.Type.(*ast.FuncType)
		if !ok {
			continue
		}
		params, ret := c.lowerSignature(ft, nil)
		for _, id := range m.Names {
			methods = append(methods, TraitMethod{
				Name:   SafeMemberName(id.Name),
				Params: params,
				Return: ret,
			})
		}
	}
	return methods, supers, unions
}

func (c *lowerCtx) collectUnionTypes(expr ast.Expr) []XType {
	switch e := expr.(type) {
	case *ast.BinaryExpr:
		if e.Op == token.OR {
			out := c.collectUnionTypes(e.X)
			out = append(out, c.collectUnionTypes(e.Y)...)
			return out
		}
	case *ast.UnaryExpr:
		if e.Op == token.TILDE {
			return []XType{c.lowerTypeExpr(e.X)}
		}
	}
	return []XType{c.lowerTypeExpr(expr)}
}

func (c *lowerCtx) lowerConstSpec(id *ast.Ident, tyNode ast.Expr, valExpr ast.Expr, doc []string) Decl {
	name := c.declXName(c.info.Defs[id], id.Name, "const")
	exported := ast.IsExported(id.Name)
	doc = c.cleanDocLines(doc, id.Name, name)
	var xty XType
	if tyNode != nil {
		xty = c.lowerTypeExpr(tyNode)
	}

	// Use go/types evaluated constant value whenever the RHS uses iota or has an exact constant value
	// that removes Go-specific iota/untyped-const ambiguity.
	var val Expr
	obj := c.info.Defs[id]
	if tc, ok := obj.(*types.Const); ok && tc.Val() != nil {
		if valExpr == nil || usesIota(valExpr) {
			val = constantToXExpr(tc.Val())
		}
	}
	if val == nil && valExpr != nil {
		val = c.lowerExpr(valExpr, c.typeOf(id))
	}
	if val == nil {
		val = &LitExpr{Raw: "0"}
	}
	return &ConstDecl{
		Exported: exported,
		Name:     name,
		Type:     xty,
		Value:    val,
		Doc:      doc,
	}
}

func usesIota(expr ast.Expr) bool {
	found := false
	ast.Inspect(expr, func(n ast.Node) bool {
		if id, ok := n.(*ast.Ident); ok && id.Name == "iota" {
			found = true
			return false
		}
		return true
	})
	return found
}

func constantToXExpr(v constant.Value) Expr {
	switch v.Kind() {
	case constant.Bool:
		if constant.BoolVal(v) {
			return &LitExpr{Raw: "true"}
		}
		return &LitExpr{Raw: "false"}
	case constant.String:
		return &LitExpr{Raw: strconv.Quote(constant.StringVal(v))}
	case constant.Int:
		return &LitExpr{Raw: v.ExactString()}
	case constant.Float:
		return &LitExpr{Raw: v.ExactString()}
	default:
		return &LitExpr{Raw: v.ExactString()}
	}
}

func (c *lowerCtx) lowerTopVarSpec(vs *ast.ValueSpec, doc []string) []Decl {
	var decls []Decl
	var xty XType
	if vs.Type != nil {
		xty = c.lowerTypeExpr(vs.Type)
	}
	if len(vs.Names) > 1 && len(vs.Values) == 1 {
		// Tuple top-level init fallback: expand sequentially or comment
		for _, id := range vs.Names {
			if id.Name == "_" {
				continue
			}
			decls = append(decls, &VarDecl{
				Exported: ast.IsExported(id.Name),
				Mutable:  true,
				Name:     SafeVarName(id.Name),
				Type:     xty,
				Doc:      doc,
			})
			doc = nil
		}
		return decls
	}

	for i, id := range vs.Names {
		if id.Name == "_" {
			continue
		}
		hasInit := i < len(vs.Values)
		var val Expr
		if hasInit {
			val = c.lowerExpr(vs.Values[i], c.typeOf(id))
		} else if xty != nil {
			val = c.zeroExprForGoType(c.typeOf(id))
		}
		ann := xty
		if ann != nil {
			if rl, ok := val.(*RecordLitExpr); ok && rl.Type != nil && printType(rl.Type) == printType(ann) {
				ann = nil
			}
		} else {
			ann = c.arraySliceTypeAnnotation(c.typeOf(id), val)
		}
		mut := false
		if obj := c.info.Defs[id]; obj != nil {
			mut = c.isPkgVarMutated(obj, hasInit)
		}
		xname := c.declXName(c.info.Defs[id], id.Name, "var")
		decls = append(decls, &VarDecl{
			Exported: ast.IsExported(id.Name),
			Mutable:  mut,
			Name:     xname,
			Type:     ann,
			Value:    val,
			Doc:      c.cleanDocLines(doc, id.Name, xname),
		})
		doc = nil
	}
	return decls
}

var externallyMutableExportedVars = map[string]bool{
	"Args":                true,
	"Stdin":               true,
	"Stdout":              true,
	"Stderr":              true,
	"Usage":               true,
	"CommandLine":         true,
	"DefaultClient":       true,
	"DefaultTransport":    true,
	"DefaultServeMux":     true,
	"DefaultRegisterer":   true,
	"DefaultResolver":     true,
	"DefaultBackoff":      true,
	"DefaultCurveIDs":     true,
	"DefaultMaxHeaderBytes": true,
}

func (c *lowerCtx) isPkgVarMutated(obj types.Object, hasInit bool) bool {
	if c.pkgMutated[obj] {
		return true
	}
	if !hasInit {
		return true
	}
	if obj.Exported() {
		return externallyMutableExportedVars[obj.Name()]
	}
	return false
}

func (c *lowerCtx) lowerFuncDecl(fd *ast.FuncDecl) Decl {
	if fd.Name == nil {
		return nil
	}
	// Skip init functions? No, preserve init functions as module-private init functions.
	doc := c.docLines(fd.Doc)
	exported := ast.IsExported(fd.Name.Name)

	var ownerType string
	var recvObj types.Object
	var recvName string
	var recvType XType
	hasRecv := false

	if fd.Recv != nil && len(fd.Recv.List) > 0 {
		hasRecv = true
		rf := fd.Recv.List[0]
		ownerType, _ = c.extractReceiverType(rf.Type)
		recvType = c.lowerTypeExpr(rf.Type)
		if len(rf.Names) > 0 && rf.Names[0].Name != "_" {
			recvName = SafeVarName(rf.Names[0].Name)
			recvObj = c.info.Defs[rf.Names[0]]
		}
	}

	declKind := "func"
	if hasRecv {
		declKind = "method"
	}
	fname := c.declXName(c.info.Defs[fd.Name], fd.Name.Name, declKind)
	fullDocName := fname
	if ownerType != "" {
		fullDocName = ownerType + "." + fname
	}
	doc = c.cleanDocLines(doc, fd.Name.Name, fullDocName)

	// Analyze mutations across the function body before lowering params/body.
	savedMutated := c.mutatedObjs
	savedNamedRets := c.namedRets
	savedRetTypes := c.retTypes
	if fd.Body != nil {
		c.mutatedObjs = collectMutatedObjects(fd.Body, c.info)
	} else {
		c.mutatedObjs = make(map[types.Object]bool)
	}
	defer func() {
		c.mutatedObjs = savedMutated
		c.namedRets = savedNamedRets
		c.retTypes = savedRetTypes
	}()

	var recv *Receiver
	if hasRecv {
		recvMut := recvObj != nil && c.mutatedObjs[recvObj]
		recv = &Receiver{
			Name:    c.localVarXName(recvObj, recvName),
			Type:    recvType,
			Mutable: recvMut,
		}
	}

	c.reserveFuncVarCollisions(fd)
	tparams := c.lowerTypeParams(fd.Type.TypeParams)
	params, ret, namedRets, retGoTypes := c.lowerFuncSignature(fd.Type)

	if fd.Body == nil {
		return &ExternFuncDecl{
			Exported:   exported,
			Receiver:   recv,
			Name:       fname,
			TypeParams: tparams,
			Params:     params,
			Return:     ret,
			Doc:        doc,
		}
	}

	// Filter named returns to ONLY those actually referenced or assigned in the function body.
	usedNamedRets := c.filterUsedNamedReturns(fd.Body, namedRets)
	c.namedRets = namedRets // keep full list for bare `return` expansion
	c.retTypes = retGoTypes

	body := c.lowerBlock(fd.Body)
	if len(usedNamedRets) > 0 {
		var pre []Stmt
		for _, nr := range usedNamedRets {
			mut := c.mutatedObjs[nr.obj]
			val := c.zeroExprForGoType(nr.goType)
			ann := nr.typ
			if rl, ok := val.(*RecordLitExpr); ok && rl.Type != nil && ann != nil && printType(rl.Type) == printType(ann) {
				ann = nil
			}
			pre = append(pre, &LetStmt{
				Mutable: mut,
				Names:   []string{nr.name},
				Type:    ann,
				Value:   val,
			})
		}
		body.Stmts = append(pre, body.Stmts...)
	}

	return &FunctionDecl{
		Exported:   exported,
		Receiver:   recv,
		Name:       fname,
		TypeParams: tparams,
		Params:     params,
		Return:     ret,
		Body:       body,
		Doc:        doc,
	}
}

func (c *lowerCtx) extractReceiverType(expr ast.Expr) (string, []TypeParam) {
	switch e := expr.(type) {
	case *ast.StarExpr:
		return c.extractReceiverType(e.X)
	case *ast.Ident:
		return SafeTypeName(e.Name), nil
	case *ast.IndexExpr:
		name, _ := c.extractReceiverType(e.X)
		var tps []TypeParam
		if id, ok := e.Index.(*ast.Ident); ok {
			tps = append(tps, TypeParam{Name: SafeTypeName(id.Name)})
		}
		return name, tps
	case *ast.IndexListExpr:
		name, _ := c.extractReceiverType(e.X)
		var tps []TypeParam
		for _, idx := range e.Indices {
			if id, ok := idx.(*ast.Ident); ok {
				tps = append(tps, TypeParam{Name: SafeTypeName(id.Name)})
			}
		}
		return name, tps
	default:
		return SafeTypeName(printType(c.lowerTypeExpr(expr))), nil
	}
}

func (c *lowerCtx) filterUsedNamedReturns(body *ast.BlockStmt, namedRets []namedReturnInfo) []namedReturnInfo {
	if len(namedRets) == 0 || body == nil {
		return nil
	}
	used := make(map[types.Object]bool)
	ast.Inspect(body, func(n ast.Node) bool {
		if id, ok := n.(*ast.Ident); ok {
			if obj := c.info.Uses[id]; obj != nil {
				used[obj] = true
			}
		}
		return true
	})
	hasBareReturn := false
	var scanBare func(ast.Node)
	scanBare = func(n ast.Node) {
		if n == nil {
			return
		}
		ast.Inspect(n, func(sub ast.Node) bool {
			if sub == nil {
				return false
			}
			if _, isLit := sub.(*ast.FuncLit); isLit && sub != n {
				return false
			}
			if rs, ok := sub.(*ast.ReturnStmt); ok && len(rs.Results) == 0 {
				hasBareReturn = true
				return false
			}
			return true
		})
	}
	scanBare(body)
	var out []namedReturnInfo
	for _, nr := range namedRets {
		if nr.obj != nil && nr.name != "" && nr.name != "_" && (used[nr.obj] || hasBareReturn) {
			out = append(out, nr)
		}
	}
	return out
}

func (c *lowerCtx) lowerSignature(ft *ast.FuncType, _ *ast.FieldList) ([]Param, XType) {
	params, ret, _, _ := c.lowerFuncSignature(ft)
	return params, ret
}

func (c *lowerCtx) lowerFuncSignature(ft *ast.FuncType) ([]Param, XType, []namedReturnInfo, []types.Type) {
	var params []Param
	if ft.Params != nil {
		for _, f := range ft.Params.List {
			_, isVariadic := f.Type.(*ast.Ellipsis)
			xty := c.lowerTypeExpr(f.Type)
			if len(f.Names) == 0 {
				params = append(params, Param{
					Name:       "_",
					Type:       xty,
					IsVariadic: isVariadic,
				})
				continue
			}
			for _, id := range f.Names {
				mut := false
				obj := c.info.Defs[id]
				if obj != nil {
					mut = c.mutatedObjs[obj]
				}
				params = append(params, Param{
					Name:       c.localVarXName(obj, id.Name),
					Type:       xty,
					Mutable:    mut,
					IsVariadic: isVariadic,
				})
			}
		}
	}

	var retTypes []XType
	var retGoTypes []types.Type
	var namedRets []namedReturnInfo
	if ft.Results != nil {
		for _, f := range ft.Results.List {
			xty := c.lowerTypeExpr(f.Type)
			goTy := c.typeOf(f.Type)
			if len(f.Names) == 0 {
				retTypes = append(retTypes, xty)
				retGoTypes = append(retGoTypes, goTy)
				continue
			}
			for _, id := range f.Names {
				retTypes = append(retTypes, xty)
				var obj *types.Var
				if o, ok := c.info.Defs[id].(*types.Var); ok {
					obj = o
				}
				effGoTy := goTy
				if obj != nil && obj.Type() != nil {
					effGoTy = obj.Type()
				}
				retGoTypes = append(retGoTypes, effGoTy)
				nname := c.localVarXName(obj, id.Name)
				if id.Name == "_" {
					nname = "_"
				}
				namedRets = append(namedRets, namedReturnInfo{
					obj:    obj,
					name:   nname,
					typ:    xty,
					goType: effGoTy,
				})
			}
		}
	}
	var ret XType
	if len(retTypes) == 1 {
		ret = retTypes[0]
	} else if len(retTypes) > 1 {
		ret = &TupleType{Elems: retTypes}
	}
	return params, ret, namedRets, retGoTypes
}

func (c *lowerCtx) lowerBlock(b *ast.BlockStmt) *BlockStmt {
	if b == nil {
		return &BlockStmt{}
	}
	out := &BlockStmt{}
	for _, st := range b.List {
		out.Stmts = append(out.Stmts, c.lowerStmt(st)...)
	}
	return out
}

func (c *lowerCtx) lowerStmt(st ast.Stmt) []Stmt {
	switch s := st.(type) {
	case *ast.BlockStmt:
		return []Stmt{c.lowerBlock(s)}
	case *ast.EmptyStmt:
		return nil
	case *ast.DeclStmt:
		gd, ok := s.Decl.(*ast.GenDecl)
		if !ok {
			return nil
		}
		switch gd.Tok {
		case token.VAR:
			var out []Stmt
			for _, sp := range gd.Specs {
				vs := sp.(*ast.ValueSpec)
				out = append(out, c.lowerLocalVarSpec(vs)...)
			}
			return out
		case token.TYPE, token.CONST:
			var out []Stmt
			for _, d := range c.lowerGenDecl(gd) {
				switch dt := d.(type) {
				case *ConstDecl:
					dt.Exported = false
				case *RecordDecl:
					dt.Exported = false
				case *TraitDecl:
					dt.Exported = false
				case *TypeAliasDecl:
					dt.Exported = false
				}
				out = append(out, &LocalTypeStmt{Decl: d})
			}
			return out
		}
		return nil
	case *ast.AssignStmt:
		return c.lowerAssignStmt(s)
	case *ast.IncDecStmt:
		op := "+= 1"
		if s.Tok == token.DEC {
			op = "-= 1"
		}
		return []Stmt{&IncDecStmt{
			Target: c.lowerExpr(s.X, nil),
			Op:     op,
		}}
	case *ast.ExprStmt:
		return []Stmt{&ExprStmt{Expr: c.lowerExpr(s.X, nil)}}
	case *ast.ReturnStmt:
		if len(s.Results) == 0 && len(c.namedRets) > 0 {
			vals := make([]Expr, 0, len(c.namedRets))
			for _, nr := range c.namedRets {
				if nr.name == "_" || nr.name == "" {
					vals = append(vals, c.zeroExprForGoType(nr.goType))
				} else {
					vals = append(vals, &IdentExpr{Name: nr.name})
				}
			}
			return []Stmt{&ReturnStmt{Values: vals}}
		}
		var vals []Expr
		for i, r := range s.Results {
			var expected types.Type
			if i < len(c.retTypes) {
				expected = c.retTypes[i]
			} else if i < len(c.namedRets) && c.namedRets[i].obj != nil {
				expected = c.namedRets[i].obj.Type()
			}
			vals = append(vals, c.lowerExpr(r, expected))
		}
		return []Stmt{&ReturnStmt{Values: vals}}
	case *ast.IfStmt:
		return c.lowerIfStmt(s)
	case *ast.SwitchStmt:
		stmts := c.lowerSwitchStmt(s)
		if s.Init != nil {
			return []Stmt{&BlockStmt{Stmts: stmts}}
		}
		return stmts
	case *ast.TypeSwitchStmt:
		stmts := c.lowerTypeSwitchStmt(s)
		if s.Init != nil {
			return []Stmt{&BlockStmt{Stmts: stmts}}
		}
		return stmts
	case *ast.ForStmt:
		stmts := c.lowerForStmt(s)
		if s.Init != nil {
			return []Stmt{&BlockStmt{Stmts: stmts}}
		}
		return stmts
	case *ast.RangeStmt:
		return c.lowerRangeStmt(s)
	case *ast.BranchStmt:
		lbl := ""
		if s.Label != nil {
			lbl = SafeLabelName(s.Label.Name)
		}
		switch s.Tok {
		case token.BREAK:
			return []Stmt{&BreakStmt{Label: lbl}}
		case token.CONTINUE:
			return []Stmt{&ContinueStmt{Label: lbl}}
		case token.GOTO:
			return []Stmt{&JumpStmt{Label: lbl}}
		}
		return nil
	case *ast.LabeledStmt:
		out := []Stmt{&LabelStmt{Name: SafeLabelName(s.Label.Name)}}
		if fs, ok := s.Stmt.(*ast.ForStmt); ok {
			out = append(out, c.lowerForStmt(fs)...)
		} else {
			out = append(out, c.lowerStmt(s.Stmt)...)
		}
		return out
	case *ast.DeferStmt:
		return []Stmt{&DeferStmt{Call: c.lowerExpr(s.Call, nil)}}
	case *ast.GoStmt:
		return []Stmt{&GoSpawnStmt{Call: c.lowerExpr(s.Call, nil)}}
	case *ast.SendStmt:
		return []Stmt{&ChanSendStmt{
			Chan: c.lowerExpr(s.Chan, nil),
			Val:  c.lowerExpr(s.Value, nil),
		}}
	case *ast.SelectStmt:
		return c.lowerSelectStmt(s)
	default:
		return nil
	}
}

func (c *lowerCtx) lowerLocalVarSpec(vs *ast.ValueSpec) []Stmt {
	var out []Stmt
	var xty XType
	if vs.Type != nil {
		xty = c.lowerTypeExpr(vs.Type)
	}
	// Multi-name single-expr: var a, b = f()
	if len(vs.Names) > 1 && len(vs.Values) == 1 {
		names := make([]string, len(vs.Names))
		muts := make([]bool, len(vs.Names))
		for i, id := range vs.Names {
			obj := c.info.Defs[id]
			names[i] = c.localVarXName(obj, id.Name)
			if obj != nil && c.mutatedObjs[obj] {
				muts[i] = true
			}
		}
		rhs := c.lowerRHSExpr(vs.Values[0], nil, len(names) == 2)
		out = append(out, &LetStmt{
			Mutables: muts,
			Names:    names,
			Value:    rhs,
		})
		return out
	}

	for i, id := range vs.Names {
		if id.Name == "_" {
			if i < len(vs.Values) {
				out = append(out, &ExprStmt{Expr: c.lowerExpr(vs.Values[i], nil)})
			}
			continue
		}
		obj := c.info.Defs[id]
		mut := obj != nil && c.mutatedObjs[obj]
		var val Expr
		if i < len(vs.Values) {
			val = c.lowerExpr(vs.Values[i], c.typeOf(id))
		} else {
			val = c.zeroExprForGoType(c.typeOf(id))
		}
		var ann XType
		if vs.Type != nil {
			ann = xty
		} else {
			ann = c.arraySliceTypeAnnotation(c.typeOf(id), val)
		}
		if rl, ok := val.(*RecordLitExpr); ok && rl.Type != nil && ann != nil && printType(rl.Type) == printType(ann) {
			ann = nil
		}
		out = append(out, &LetStmt{
			Mutable: mut,
			Names:   []string{c.localVarXName(obj, id.Name)},
			Type:    ann,
			Value:   val,
		})
	}
	return out
}

func (c *lowerCtx) lowerAssignStmt(s *ast.AssignStmt) []Stmt {
	if s.Tok == token.DEFINE {
		return c.lowerDefineAssign(s)
	}
	op := s.Tok.String() // "=", "+=", ...
	if op == "&^=" {
		// x &^= y  -->  x &= (~y)
		if len(s.Lhs) == 1 && len(s.Rhs) == 1 {
			lt := c.typeOf(s.Lhs[0])
			lhs := c.lowerExpr(s.Lhs[0], nil)
			rhs := &UnaryExpr{Op: "~", Operand: c.castForBitClear(s.Rhs[0], lt, c.lowerExpr(s.Rhs[0], lt))}
			return []Stmt{&AssignStmt{Op: "&=", Left: []Expr{lhs}, Right: []Expr{rhs}}}
		}
	}

	// Detect x = append(x, ...) idiom -> clean x.appending(...) / x.extend(...)
	left := make([]Expr, len(s.Lhs))
	for i, l := range s.Lhs {
		left[i] = c.lowerExpr(l, nil)
	}
	right := make([]Expr, len(s.Rhs))
	isTwoOk := len(s.Lhs) == 2 && len(s.Rhs) == 1
	for i, r := range s.Rhs {
		var expected types.Type
		if i < len(s.Lhs) {
			expected = c.typeOf(s.Lhs[i])
		}
		right[i] = c.lowerRHSExpr(r, expected, isTwoOk)
	}
	return []Stmt{&AssignStmt{Op: op, Left: left, Right: right}}
}

func (c *lowerCtx) lowerDefineAssign(s *ast.AssignStmt) []Stmt {
	// Check whether all LHS variables are new definitions or some are reassignments (Go := reuse)
	allNew := true
	anyNew := false
	for _, l := range s.Lhs {
		id, ok := l.(*ast.Ident)
		if !ok || id.Name == "_" {
			continue
		}
		if c.info.Defs[id] != nil {
			anyNew = true
		} else {
			allNew = false
		}
	}

	isTwoOk := len(s.Lhs) == 2 && len(s.Rhs) == 1
	if allNew && anyNew {
		if len(s.Lhs) == len(s.Rhs) {
			var out []Stmt
			for i, l := range s.Lhs {
				id, ok := l.(*ast.Ident)
				if !ok {
					continue
				}
				if id.Name == "_" {
					out = append(out, &ExprStmt{Expr: c.lowerExpr(s.Rhs[i], nil)})
					continue
				}
				obj := c.info.Defs[id]
				mut := obj != nil && c.mutatedObjs[obj]
				val := c.lowerExpr(s.Rhs[i], c.typeOf(id))
				ann := c.arraySliceTypeAnnotation(c.typeOf(id), val)
				out = append(out, &LetStmt{
					Mutable: mut,
					Names:   []string{c.localVarXName(obj, id.Name)},
					Type:    ann,
					Value:   val,
				})
			}
			return out
		}
		// Tuple unpack: let (mutable a, b) = expr
		names := make([]string, len(s.Lhs))
		muts := make([]bool, len(s.Lhs))
		for i, l := range s.Lhs {
			if id, ok := l.(*ast.Ident); ok {
				obj := c.info.Defs[id]
				names[i] = c.localVarXName(obj, id.Name)
				if obj != nil && c.mutatedObjs[obj] {
					muts[i] = true
				}
			} else {
				names[i] = "_"
			}
		}
		rhs := c.lowerRHSExpr(s.Rhs[0], nil, isTwoOk)
		return []Stmt{&LetStmt{Mutables: muts, Names: names, Value: rhs}}
	}

	// Mixed define + reassign (e.g. `v, err := f()` where `err` already exists):
	// Declare newly defined vars before assigning, or emit assignment if none are new.
	var out []Stmt
	for _, l := range s.Lhs {
		if id, ok := l.(*ast.Ident); ok && id.Name != "_" && c.info.Defs[id] != nil {
			obj := c.info.Defs[id]
			ann := c.lowerGoType(obj.Type())
			val := c.zeroExprForGoType(obj.Type())
			if rl, ok := val.(*RecordLitExpr); ok && rl.Type != nil && ann != nil && printType(rl.Type) == printType(ann) {
				ann = nil
			}
			out = append(out, &LetStmt{
				Mutable: true,
				Names:   []string{c.localVarXName(obj, id.Name)},
				Type:    ann,
				Value:   val,
			})
		}
	}
	left := make([]Expr, len(s.Lhs))
	for i, l := range s.Lhs {
		left[i] = c.lowerExpr(l, nil)
	}
	right := make([]Expr, len(s.Rhs))
	for i, r := range s.Rhs {
		var expected types.Type
		if i < len(s.Lhs) {
			expected = c.typeOf(s.Lhs[i])
		}
		right[i] = c.lowerRHSExpr(r, expected, isTwoOk)
	}
	out = append(out, &AssignStmt{Op: "=", Left: left, Right: right})
	return out
}

func (c *lowerCtx) lowerRHSExpr(r ast.Expr, expected types.Type, isTwoOk bool) Expr {
	if isTwoOk {
		if ta, ok := r.(*ast.TypeAssertExpr); ok && ta.Type != nil {
			return &TryAsExpr{
				Expr: c.lowerExpr(ta.X, nil),
				Type: c.lowerTypeExpr(ta.Type),
			}
		}
	}
	return c.lowerExpr(r, expected)
}

func (c *lowerCtx) lowerIfStmt(s *ast.IfStmt) []Stmt {
	var out []Stmt
	if s.Init != nil {
		out = append(out, c.lowerStmt(s.Init)...)
	}
	cond := c.lowerExpr(s.Cond, nil)
	thenBlk := c.lowerBlock(s.Body)
	var elseSt Stmt
	if s.Else != nil {
		switch e := s.Else.(type) {
		case *ast.BlockStmt:
			elseSt = c.lowerBlock(e)
		case *ast.IfStmt:
			if e.Init == nil {
				nested := c.lowerIfStmt(e)
				if len(nested) == 1 {
					elseSt = nested[0]
				} else {
					elseSt = &BlockStmt{Stmts: nested}
				}
			} else {
				elseSt = &BlockStmt{Stmts: c.lowerIfStmt(e)}
			}
		}
	}
	out = append(out, &IfStmt{Cond: cond, Then: thenBlk, Else: elseSt})
	if s.Init != nil {
		return []Stmt{&BlockStmt{Stmts: out}}
	}
	return out
}

func (c *lowerCtx) lowerSwitchStmt(s *ast.SwitchStmt) []Stmt {
	var out []Stmt
	if s.Init != nil {
		out = append(out, c.lowerStmt(s.Init)...)
	}
	var tagExpr Expr
	if s.Tag != nil {
		// Go `switch true {` is equivalent to conditionless `when { ... }`
		if id, ok := s.Tag.(*ast.Ident); !ok || id.Name != "true" {
			tagExpr = c.lowerExpr(s.Tag, nil)
		}
	}
	var tagGoType types.Type
	if s.Tag != nil {
		tagGoType = c.typeOf(s.Tag)
	}

	ws := &WhenStmt{Value: tagExpr}
	var clauses []*ast.CaseClause
	for _, st := range s.Body.List {
		if cc, ok := st.(*ast.CaseClause); ok {
			clauses = append(clauses, cc)
		}
	}

	var defaultCase *WhenCase
	for i := 0; i < len(clauses); i++ {
		cc := clauses[i]
		// Expand fallthrough chains into each matching arm without skipping subsequent arms.
		var pats []Expr
		for _, p := range cc.List {
			pats = append(pats, c.lowerExpr(p, tagGoType))
		}
		body := &BlockStmt{}
		for j := i; j < len(clauses); j++ {
			cur := clauses[j]
			stmts, hasFallthrough := c.lowerCaseBody(cur.Body)
			if j > i && len(stmts) > 0 && len(body.Stmts) > 0 {
				body.Stmts = append(body.Stmts, &BlockStmt{Stmts: stmts})
			} else {
				body.Stmts = append(body.Stmts, stmts...)
			}
			if !hasFallthrough {
				break
			}
		}
		wc := WhenCase{
			Patterns: pats,
			Body:     body,
		}
		if len(pats) == 0 {
			copyWc := wc
			defaultCase = &copyWc
		} else {
			ws.Cases = append(ws.Cases, wc)
		}
	}
	if defaultCase != nil {
		ws.Cases = append(ws.Cases, *defaultCase)
	}
	out = append(out, ws)
	return out
}

func (c *lowerCtx) lowerCaseBody(stmts []ast.Stmt) ([]Stmt, bool) {
	var out []Stmt
	hasFallthrough := false
	for _, st := range stmts {
		if br, ok := st.(*ast.BranchStmt); ok && br.Tok == token.FALLTHROUGH {
			hasFallthrough = true
			continue
		}
		out = append(out, c.lowerStmt(st)...)
	}
	return out, hasFallthrough
}

func (c *lowerCtx) lowerTypeSwitchStmt(s *ast.TypeSwitchStmt) []Stmt {
	var out []Stmt
	if s.Init != nil {
		out = append(out, c.lowerStmt(s.Init)...)
	}
	var bindName string
	var exprAst ast.Expr
	switch ass := s.Assign.(type) {
	case *ast.AssignStmt:
		if len(ass.Lhs) == 1 {
			if id, ok := ass.Lhs[0].(*ast.Ident); ok && id.Name != "_" {
				bindName = SafeVarName(id.Name)
			}
		}
		if len(ass.Rhs) == 1 {
			if ta, ok := ass.Rhs[0].(*ast.TypeAssertExpr); ok {
				exprAst = ta.X
			}
		}
	case *ast.ExprStmt:
		if ta, ok := ass.X.(*ast.TypeAssertExpr); ok {
			exprAst = ta.X
		}
	}

	ws := &WhenStmt{
		Value: c.lowerExpr(exprAst, nil),
	}
	for _, st := range s.Body.List {
		cc, ok := st.(*ast.CaseClause)
		if !ok {
			continue
		}
		var pats []Expr
		for _, t := range cc.List {
			pats = append(pats, c.lowerTypeSwitchPattern(t))
		}
		body := &BlockStmt{}
		for _, b := range cc.Body {
			body.Stmts = append(body.Stmts, c.lowerStmt(b)...)
		}
		armBind := ""
		if bindName != "" && len(cc.List) > 0 && caseUsesBindVar(cc, bindName, c) {
			armBind = bindName
		}
		ws.Cases = append(ws.Cases, WhenCase{
			Patterns: pats,
			BindVar:  armBind,
			Body:     body,
		})
	}
	out = append(out, ws)
	return out
}

func caseUsesBindVar(cc *ast.CaseClause, bindXName string, c *lowerCtx) bool {
	if obj := c.info.Implicits[cc]; obj != nil {
		used := false
		for _, st := range cc.Body {
			ast.Inspect(st, func(n ast.Node) bool {
				if id, ok := n.(*ast.Ident); ok && c.info.Uses[id] == obj {
					used = true
					return false
				}
				return true
			})
		}
		return used
	}
	return true
}

func (c *lowerCtx) lowerTypeSwitchPattern(t ast.Expr) Expr {
	// If t is `nil`, match nil
	if id, ok := t.(*ast.Ident); ok && id.Name == "nil" {
		return &IdentExpr{Name: "nil"}
	}
	// Inspect exact Go type so `interface{ Unwrap() error }` and `interface{ Unwrap() []error }`
	// produce distinct, unambiguous trait patterns instead of duplicate `implement Unwrap =>`!
	if tv, ok := c.info.Types[t]; ok && tv.Type != nil {
		if iface, isIface := tv.Type.(*types.Interface); isIface && !iface.Empty() {
			var ms []TraitMethod
			for i := 0; i < iface.NumMethods(); i++ {
				m := iface.Method(i)
				sig := m.Type().(*types.Signature)
				ms = append(ms, c.lowerTypesMethodSig(m.Name(), sig))
			}
			return &TraitPatternExpr{Type: &TraitObjectType{Methods: ms}}
		}
	}
	return &TraitPatternExpr{Type: c.lowerTypeExpr(t)}
}

func (c *lowerCtx) lowerForStmt(s *ast.ForStmt) []Stmt {
	if s.Init == nil && s.Post == nil {
		if s.Cond == nil {
			return []Stmt{&LoopStmt{Body: c.lowerBlock(s.Body)}}
		}
		return []Stmt{&WhileStmt{
			Cond: c.lowerExpr(s.Cond, nil),
			Body: c.lowerBlock(s.Body),
		}}
	}
	var initSt Stmt
	if s.Init != nil {
		inits := c.lowerStmt(s.Init)
		if len(inits) == 1 {
			initSt = inits[0]
		} else if len(inits) > 1 {
			initSt = &BlockStmt{Stmts: inits}
		}
	}
	var cond Expr
	if s.Cond != nil {
		cond = c.lowerExpr(s.Cond, nil)
	}
	var postSt Stmt
	if s.Post != nil {
		posts := c.lowerStmt(s.Post)
		if len(posts) == 1 {
			postSt = posts[0]
		} else if len(posts) > 1 {
			postSt = &BlockStmt{Stmts: posts}
		}
	}
	return []Stmt{&ForClassicStmt{
		Init: initSt,
		Cond: cond,
		Post: postSt,
		Body: c.lowerBlock(s.Body),
	}}
}

func rangeKindOf(t types.Type) string {
	if t == nil {
		return ""
	}
	if tp, ok := t.(*types.TypeParam); ok {
		if iface, ok := tp.Constraint().Underlying().(*types.Interface); ok {
			for i := 0; i < iface.NumEmbeddeds(); i++ {
				emb := iface.EmbeddedType(i)
				if u, isUnion := emb.(*types.Union); isUnion && u.Len() > 0 {
					first := rangeKindOf(u.Term(0).Type())
					if first == "" {
						continue
					}
					allSame := true
					for j := 1; j < u.Len(); j++ {
						if rangeKindOf(u.Term(j).Type()) != first {
							allSame = false
							break
						}
					}
					if allSame {
						return first
					}
				} else if k := rangeKindOf(emb); k != "" {
					return k
				}
			}
		}
		return ""
	}
	switch ut := t.Underlying().(type) {
	case *types.Basic:
		if ut.Info()&types.IsInteger != 0 {
			return "int"
		}
		if ut.Info()&types.IsString != 0 {
			return "string"
		}
	case *types.Slice, *types.Array:
		return "slice"
	case *types.Pointer:
		if _, isArr := ut.Elem().Underlying().(*types.Array); isArr {
			return "slice"
		}
	case *types.Map:
		return "map"
	case *types.Chan:
		return "chan"
	case *types.Signature:
		return "iter"
	}
	return ""
}

func (c *lowerCtx) lowerRangeStmt(s *ast.RangeStmt) []Stmt {
	key := "_"
	val := ""
	if s.Key != nil {
		if id, ok := s.Key.(*ast.Ident); ok {
			key = c.localVarXName(c.info.Defs[id], id.Name)
		}
	}
	if s.Value != nil {
		if id, ok := s.Value.(*ast.Ident); ok {
			val = c.localVarXName(c.info.Defs[id], id.Name)
		}
	}
	iter := c.lowerExpr(s.X, nil)
	kind := rangeKindOf(c.typeOf(s.X))
	switch kind {
	case "int":
		iterGoTy := c.typeOf(s.X)
		if iterGoTy != nil && key != "_" {
			isNonDefaultInt := false
			if _, isNamed := iterGoTy.(*types.Named); isNamed {
				isNonDefaultInt = true
			} else if b, ok := iterGoTy.Underlying().(*types.Basic); ok && b.Kind() != types.Int && b.Kind() != types.UntypedInt {
				isNonDefaultInt = true
			}
			if isNonDefaultInt {
				return []Stmt{&BlockStmt{
					Stmts: []Stmt{
						&ForClassicStmt{
							Init: &LetStmt{
								Mutable: true,
								Names:   []string{key},
								Type:    c.lowerGoType(iterGoTy),
								Value:   &LitExpr{Raw: "0"},
							},
							Cond: &BinaryExpr{Op: "<", Left: &IdentExpr{Name: key}, Right: iter},
							Post: &AssignStmt{
								Op:    "+=",
								Left:  []Expr{&IdentExpr{Name: key}},
								Right: []Expr{&LitExpr{Raw: "1"}},
							},
							Body: c.lowerBlock(s.Body),
						},
					},
				}}
			}
		}
		iter = &RangeExpr{Start: &LitExpr{Raw: "0"}, End: iter}
	case "slice":
		if val == "" || val == "_" {
			// 1-var `for i in slice` or `for i, _ in slice` iterates indices in Go
			val = ""
			iter = &RangeExpr{
				Start: &LitExpr{Raw: "0"},
				End:   &CallExpr{Func: &MemberExpr{Base: iter, Member: "length"}},
			}
		} else if key == "_" {
			// `for _, v in slice` -> `for v in slice`
			key = val
			val = ""
		}
	case "map":
		if val == "" || val == "_" {
			val = ""
			iter = &CallExpr{Func: &MemberExpr{Base: iter, Member: "keys"}}
		} else if key == "_" {
			key = val
			val = ""
			iter = &CallExpr{Func: &MemberExpr{Base: iter, Member: "values"}}
		}
	case "string":
		if (val == "" || val == "_") && key != "_" {
			// 1-var `for i := range str` yields byte indices in Go -> make explicit `for (i, _) in str`
			val = "_"
		} else if key == "_" && val != "" && val != "_" {
			key = val
			val = ""
		}
	}
	return []Stmt{&ForInStmt{
		Key:  key,
		Val:  val,
		Iter: iter,
		Body: c.lowerBlock(s.Body),
	}}
}

func (c *lowerCtx) lowerSelectStmt(s *ast.SelectStmt) []Stmt {
	sel := &SelectStmt{}
	for _, st := range s.Body.List {
		cc, ok := st.(*ast.CommClause)
		if !ok {
			continue
		}
		var comm Stmt
		if cc.Comm != nil {
			stmts := c.lowerStmt(cc.Comm)
			if len(stmts) > 0 {
				comm = stmts[0]
			}
		}
		body := &BlockStmt{}
		for _, b := range cc.Body {
			body.Stmts = append(body.Stmts, c.lowerStmt(b)...)
		}
		sel.Cases = append(sel.Cases, SelectCase{Comm: comm, Body: body})
	}
	return []Stmt{sel}
}

func (c *lowerCtx) lowerExpr(expr ast.Expr, expected types.Type) Expr {
	if expr == nil {
		return &IdentExpr{Name: "nil"}
	}
	switch e := expr.(type) {
	case *ast.ParenExpr:
		return c.lowerExpr(e.X, expected)
	case *ast.BasicLit:
		return c.lowerBasicLit(e)
	case *ast.Ident:
		if e.Name == "nil" {
			return c.nilForType(expected, e)
		}
		if e.Name == "true" || e.Name == "false" {
			return &LitExpr{Raw: e.Name}
		}
		if e.Name == "iota" {
			if tv, ok := c.info.Types[e]; ok && tv.Value != nil {
				return constantToXExpr(tv.Value)
			}
			return &LitExpr{Raw: "0"}
		}
		obj := c.info.Uses[e]
		if obj != nil {
			if r, ok := c.declRenames[obj]; ok {
				return &IdentExpr{Name: r}
			}
		}
		if tc, ok := obj.(*types.Const); ok {
			if tc.Pkg() != nil && tc.Pkg().Path() == c.pkgPath {
				return &IdentExpr{Name: SafeConstName(e.Name)}
			}
			if tc.Pkg() == nil {
				// Predeclared const (true/false/iota)
				return &IdentExpr{Name: e.Name}
			}
		}
		if obj != nil {
			if _, isConst := obj.(*types.Const); isConst {
				return &IdentExpr{Name: SafeConstName(e.Name)}
			}
		}
		return &IdentExpr{Name: SafeVarName(e.Name)}
	case *ast.UnaryExpr:
		if e.Op == token.AND {
			// Check for `&T{...}` -> `&T { ... }`
			return &UnaryExpr{Op: "&", Operand: c.lowerExpr(e.X, nil)}
		}
		if e.Op == token.XOR {
			return &UnaryExpr{Op: "~", Operand: c.lowerExpr(e.X, expected)}
		}
		if e.Op == token.NOT {
			return &UnaryExpr{Op: "not", Operand: c.lowerExpr(e.X, nil)}
		}
		if e.Op == token.ARROW {
			return &UnaryExpr{Op: "<-", Operand: c.lowerExpr(e.X, nil)}
		}
		return &UnaryExpr{Op: e.Op.String(), Operand: c.lowerExpr(e.X, expected)}
	case *ast.StarExpr:
		// In expression context, *ast.StarExpr is pointer dereference
		return &UnaryExpr{Op: "*", Operand: c.lowerExpr(e.X, nil)}
	case *ast.BinaryExpr:
		if e.Op == token.AND_NOT {
			// Go `a &^ b` -> `a & (~b)` (typing untyped RHS to LHS type first so ~const does not overflow unsigned LHS)
			lt := c.typeOf(e.X)
			l := c.lowerExpr(e.X, expected)
			r := c.castForBitClear(e.Y, lt, c.lowerExpr(e.Y, lt))
			return &BinaryExpr{Op: "&", Left: l, Right: &UnaryExpr{Op: "~", Operand: r}}
		}
		op := e.Op.String()
		if op == "&&" {
			op = "and"
		} else if op == "||" {
			op = "or"
		}
		var lexp, rexp types.Type
		if op == "==" || op == "!=" {
			lexp = c.typeOf(e.Y)
			rexp = c.typeOf(e.X)
		} else {
			lexp = expected
			rexp = expected
		}
		return &BinaryExpr{
			Op:    op,
			Left:  c.lowerExpr(e.X, lexp),
			Right: c.lowerExpr(e.Y, rexp),
		}
	case *ast.SelectorExpr:
		return c.lowerSelector(e)
	case *ast.CallExpr:
		return c.lowerCall(e)
	case *ast.IndexExpr:
		if tv, ok := c.info.Types[e]; ok && tv.IsType() {
			return &IdentExpr{Name: printType(c.lowerTypeExpr(e))}
		}
		if base, args, ok := c.isGenericFuncInst(e); ok {
			xargs := make([]XType, len(args))
			for i, a := range args {
				xargs[i] = c.lowerTypeExpr(a)
			}
			return &GenericInstExpr{Base: c.lowerExpr(base, nil), TypeArgs: xargs}
		}
		return &IndexExpr{
			Base:  c.lowerExpr(e.X, nil),
			Index: c.lowerExpr(e.Index, nil),
		}
	case *ast.IndexListExpr:
		if tv, ok := c.info.Types[e]; ok && tv.IsType() {
			return &IdentExpr{Name: printType(c.lowerTypeExpr(e))}
		}
		if base, args, ok := c.isGenericFuncInst(e); ok {
			xargs := make([]XType, len(args))
			for i, a := range args {
				xargs[i] = c.lowerTypeExpr(a)
			}
			return &GenericInstExpr{Base: c.lowerExpr(base, nil), TypeArgs: xargs}
		}
		return &IndexExpr{
			Base:  c.lowerExpr(e.X, nil),
			Index: c.lowerExpr(e.Indices[0], nil),
		}
	case *ast.SliceExpr:
		var low, high, max Expr
		if e.Low != nil {
			low = c.lowerExpr(e.Low, nil)
		}
		if e.High != nil {
			high = c.lowerExpr(e.High, nil)
		}
		if e.Max != nil {
			max = c.lowerExpr(e.Max, nil)
		}
		return &SliceExpr{
			Base: c.lowerExpr(e.X, nil),
			Low:  low,
			High: high,
			Max:  max,
		}
	case *ast.CompositeLit:
		return c.lowerCompositeLit(e, expected)
	case *ast.FuncLit:
		savedMutated := c.mutatedObjs
		savedRets := c.retTypes
		savedNamed := c.namedRets
		mergedMut := make(map[types.Object]bool, len(c.mutatedObjs))
		for k, v := range c.mutatedObjs {
			mergedMut[k] = v
		}
		for k, v := range collectMutatedObjects(e.Body, c.info) {
			mergedMut[k] = v
		}
		c.mutatedObjs = mergedMut
		params, ret, namedRets, retGoTypes := c.lowerFuncSignature(e.Type)
		usedNamedRets := c.filterUsedNamedReturns(e.Body, namedRets)
		c.retTypes = retGoTypes
		c.namedRets = namedRets
		body := c.lowerBlock(e.Body)
		if len(usedNamedRets) > 0 {
			var pre []Stmt
			for _, nr := range usedNamedRets {
				mut := c.mutatedObjs[nr.obj]
				val := c.zeroExprForGoType(nr.goType)
				ann := nr.typ
				if rl, ok := val.(*RecordLitExpr); ok && rl.Type != nil && ann != nil && printType(rl.Type) == printType(ann) {
					ann = nil
				}
				pre = append(pre, &LetStmt{
					Mutable: mut,
					Names:   []string{nr.name},
					Type:    ann,
					Value:   val,
				})
			}
			body.Stmts = append(pre, body.Stmts...)
		}
		c.mutatedObjs = savedMutated
		c.retTypes = savedRets
		c.namedRets = savedNamed
		return &LambdaExpr{Params: params, Return: ret, Body: body}
	case *ast.TypeAssertExpr:
		if e.Type == nil {
			return c.lowerExpr(e.X, expected)
		}
		return &AssertAsExpr{
			Expr: c.lowerExpr(e.X, nil),
			Type: c.lowerTypeExpr(e.Type),
		}
	default:
		return &RawExpr{Text: fmt.Sprintf("/* unhandled %T */ ()", expr)}
	}
}

func (c *lowerCtx) isGenericFuncInst(expr ast.Expr) (ast.Expr, []ast.Expr, bool) {
	var base ast.Expr
	var args []ast.Expr
	switch e := expr.(type) {
	case *ast.IndexExpr:
		base = e.X
		args = []ast.Expr{e.Index}
	case *ast.IndexListExpr:
		base = e.X
		args = e.Indices
	default:
		return nil, nil, false
	}
	if id, ok := base.(*ast.Ident); ok {
		if _, isInst := c.info.Instances[id]; isInst {
			return base, args, true
		}
	}
	if sel, ok := base.(*ast.SelectorExpr); ok {
		if _, isInst := c.info.Instances[sel.Sel]; isInst {
			return base, args, true
		}
	}
	for _, a := range args {
		if tv, ok := c.info.Types[a]; ok && tv.IsType() {
			return base, args, true
		}
		switch a.(type) {
		case *ast.ArrayType, *ast.MapType, *ast.StructType, *ast.InterfaceType, *ast.ChanType, *ast.FuncType:
			return base, args, true
		}
	}
	return nil, nil, false
}

func (c *lowerCtx) lowerBasicLit(b *ast.BasicLit) Expr {
	switch b.Kind {
	case token.INT:
		raw := strings.ReplaceAll(b.Value, "_", "")
		if len(raw) >= 2 && raw[0] == '0' && raw[1] >= '0' && raw[1] <= '7' {
			// Go octal 0666 -> X octal 0o666
			return &LitExpr{Raw: "0o" + raw[1:]}
		}
		return &LitExpr{Raw: b.Value}
	case token.FLOAT:
		return &LitExpr{Raw: b.Value}
	case token.IMAG:
		return &LitExpr{Raw: b.Value}
	case token.CHAR:
		return &LitExpr{Raw: b.Value}
	case token.STRING:
		if strings.HasPrefix(b.Value, "`") {
			// Convert raw Go backtick string to regular escaped X string so backticks stay clean
			inner := b.Value[1 : len(b.Value)-1]
			return &LitExpr{Raw: strconv.Quote(inner)}
		}
		return &LitExpr{Raw: b.Value}
	default:
		return &LitExpr{Raw: b.Value}
	}
}

func (c *lowerCtx) nilForType(_ types.Type, _ ast.Expr) Expr {
	return &IdentExpr{Name: "nil"}
}

func (c *lowerCtx) lowerSelector(s *ast.SelectorExpr) Expr {
	// 1. Package-qualified reference (e.g. errors.New -> errors::create, utf8.RuneError -> utf8::RUNE_ERROR)
	if baseId, ok := s.X.(*ast.Ident); ok {
		if pkgName, isPkg := c.info.Uses[baseId].(*types.PkgName); isPkg {
			pkgPath := pkgName.Imported().Path()
			c.usedImports[pkgPath] = true
			alias := c.pkgAliases[pkgPath]
			if alias == "" {
				alias = DefaultPkgAlias(pkgPath)
			}
			obj := c.info.Uses[s.Sel]
			return &StaticMemberExpr{
				Base:   alias,
				Member: c.qualifiedSymbolXName(obj, s.Sel.Name),
			}
		}
	}

	// 2. Instance field/method vs MethodExpr via go/types Selection!
	if sel, ok := c.info.Selections[s]; ok {
		switch sel.Kind() {
		case types.FieldVal:
			baseExpr := c.promotedSelectorBase(s.X, sel.Index())
			return &MemberExpr{
				Base:   baseExpr,
				Member: c.fieldXName(sel.Obj(), s.Sel.Name),
			}
		case types.MethodVal:
			baseExpr := c.promotedSelectorBase(s.X, sel.Index())
			return &MemberExpr{
				Base:   baseExpr,
				Member: c.declXName(sel.Obj(), s.Sel.Name, "method"),
			}
		case types.MethodExpr:
			return &StaticMemberExpr{
				Base:   printType(c.lowerTypeExpr(s.X)),
				Member: c.declXName(sel.Obj(), s.Sel.Name, "method"),
			}
		}
	}

	return &MemberExpr{
		Base:   c.lowerExpr(s.X, nil),
		Member: SafeMemberName(s.Sel.Name),
	}
}

func (c *lowerCtx) qualifiedSymbolXName(obj types.Object, fallback string) string {
	switch obj.(type) {
	case *types.TypeName:
		return SafeTypeName(fallback)
	case *types.Const:
		return SafeConstName(fallback)
	default:
		return SafeVarName(fallback)
	}
}

func (c *lowerCtx) lowerCall(call *ast.CallExpr) Expr {
	// 1. Type conversion: T(x) via go/types IsType()!
	if tv, ok := c.info.Types[call.Fun]; ok && tv.IsType() && len(call.Args) == 1 {
		target := c.lowerTypeExpr(call.Fun)
		arg := c.lowerExpr(call.Args[0], tv.Type)
		return &CastExpr{Expr: arg, Type: target}
	}

	// 2. Builtin functions via go/types Builtin!
	if id, ok := call.Fun.(*ast.Ident); ok {
		if b, isBuiltin := c.info.Uses[id].(*types.Builtin); isBuiltin {
			return c.lowerBuiltinCall(b.Name(), call)
		}
	}

	// 3. Normal call
	var sig *types.Signature
	if fnType := c.typeOf(call.Fun); fnType != nil {
		if s, ok := fnType.Underlying().(*types.Signature); ok {
			sig = s
		}
	}

	fnExpr := c.lowerExpr(call.Fun, nil)
	args := make([]Expr, len(call.Args))
	for i, a := range call.Args {
		var ptype types.Type
		if sig != nil && sig.Params() != nil {
			if i < sig.Params().Len() {
				ptype = sig.Params().At(i).Type()
			} else if sig.Variadic() && sig.Params().Len() > 0 {
				last := sig.Params().At(sig.Params().Len() - 1).Type()
				if sl, ok := last.(*types.Slice); ok {
					ptype = sl.Elem()
				}
			}
		}
		args[i] = c.lowerExpr(a, ptype)
	}
	return &CallExpr{Func: fnExpr, Args: args, HasDots: call.Ellipsis.IsValid()}
}

func (c *lowerCtx) lowerBuiltinCall(name string, call *ast.CallExpr) Expr {
	switch name {
	case "len":
		if len(call.Args) == 1 {
			return &CallExpr{
				Func: &MemberExpr{Base: c.lowerExpr(call.Args[0], nil), Member: "length"},
			}
		}
	case "cap":
		if len(call.Args) == 1 {
			return &CallExpr{
				Func: &MemberExpr{Base: c.lowerExpr(call.Args[0], nil), Member: "capacity"},
			}
		}
	case "make":
		if len(call.Args) >= 1 {
			xty := c.lowerTypeExpr(call.Args[0])
			goTy := c.typeOf(call.Args[0])
			kind := ""
			if goTy != nil {
				switch goTy.Underlying().(type) {
				case *types.Slice:
					kind = "slice"
				case *types.Map:
					kind = "map"
				case *types.Chan:
					kind = "chan"
				}
			}
			if kind == "" {
				kind = rangeKindOf(goTy)
			}
			if kind == "" {
				switch xty.(type) {
				case *SliceType:
					kind = "slice"
				case *MapType:
					kind = "map"
				case *ChanType:
					kind = "chan"
				}
			}
			switch kind {
			case "slice":
				if len(call.Args) == 2 {
					return &TypeMethodCallExpr{
						Type:   xty,
						Method: "with_length",
						Args:   []Expr{c.lowerExpr(call.Args[1], nil)},
					}
				}
				if len(call.Args) == 3 {
					lenArg := c.lowerExpr(call.Args[1], nil)
					capArg := c.lowerExpr(call.Args[2], nil)
					if lit, ok := lenArg.(*LitExpr); ok && lit.Raw == "0" {
						return &TypeMethodCallExpr{
							Type:   xty,
							Method: "with_capacity",
							Args:   []Expr{capArg},
						}
					}
					return &TypeMethodCallExpr{
						Type:   xty,
						Method: "with_length_and_capacity",
						Args:   []Expr{lenArg, capArg},
					}
				}
			case "map":
				var args []Expr
				method := "new"
				if len(call.Args) == 2 {
					method = "with_capacity"
					args = []Expr{c.lowerExpr(call.Args[1], nil)}
				}
				return &TypeMethodCallExpr{Type: xty, Method: method, Args: args}
			case "chan":
				var args []Expr
				if len(call.Args) == 2 {
					args = []Expr{c.lowerExpr(call.Args[1], nil)}
				}
				return &TypeMethodCallExpr{Type: xty, Method: "new", Args: args}
			}
		}
	case "new":
		if len(call.Args) == 1 {
			goTy := c.typeOf(call.Args[0])
			xty := c.lowerTypeExpr(call.Args[0])
			if goTy != nil {
				if _, isStruct := goTy.Underlying().(*types.Struct); isStruct {
					return &UnaryExpr{Op: "&", Operand: &RecordLitExpr{Type: xty}}
				}
			}
			return &UnaryExpr{Op: "&", Operand: &TypeMethodCallExpr{Type: xty, Method: "zero"}}
		}
	case "append":
		if len(call.Args) >= 2 {
			sliceGoTy := c.typeOf(call.Args[0])
			var elemGoTy types.Type
			if sliceGoTy != nil {
				if sl, ok := sliceGoTy.Underlying().(*types.Slice); ok {
					elemGoTy = sl.Elem()
				}
			}
			base := c.lowerExpr(call.Args[0], nil)
			if al, isArrLit := base.(*ArrayLitExpr); isArrLit && len(al.Elems) == 0 && sliceGoTy != nil {
				base = &TypeMethodCallExpr{
					Type:   c.lowerGoType(sliceGoTy),
					Method: "with_length",
					Args:   []Expr{&LitExpr{Raw: "0"}},
				}
			}
			if call.Ellipsis.IsValid() && len(call.Args) == 2 {
				return &CallExpr{
					Func: &MemberExpr{Base: base, Member: "extend"},
					Args: []Expr{c.lowerExpr(call.Args[1], sliceGoTy)},
				}
			}
			if len(call.Args) == 2 {
				return &CallExpr{
					Func: &MemberExpr{Base: base, Member: "appending"},
					Args: []Expr{c.lowerExpr(call.Args[1], elemGoTy)},
				}
			}
			elems := make([]Expr, len(call.Args)-1)
			for i, a := range call.Args[1:] {
				elems[i] = c.lowerExpr(a, elemGoTy)
			}
			return &CallExpr{
				Func: &MemberExpr{Base: base, Member: "appending_all"},
				Args: []Expr{&ArrayLitExpr{Elems: elems}},
			}
		}
	case "copy":
		if len(call.Args) == 2 {
			return &CallExpr{
				Func: &MemberExpr{Base: c.lowerExpr(call.Args[0], nil), Member: "copy_from"},
				Args: []Expr{c.lowerExpr(call.Args[1], nil)},
			}
		}
	case "delete":
		if len(call.Args) == 2 {
			return &CallExpr{
				Func: &MemberExpr{Base: c.lowerExpr(call.Args[0], nil), Member: "remove"},
				Args: []Expr{c.lowerExpr(call.Args[1], nil)},
			}
		}
	case "clear":
		if len(call.Args) == 1 {
			return &CallExpr{
				Func: &MemberExpr{Base: c.lowerExpr(call.Args[0], nil), Member: "clear"},
			}
		}
	case "close":
		if len(call.Args) == 1 {
			return &CallExpr{
				Func: &MemberExpr{Base: c.lowerExpr(call.Args[0], nil), Member: "close"},
			}
		}
	case "real":
		if len(call.Args) == 1 {
			return &CallExpr{Func: &MemberExpr{Base: c.lowerExpr(call.Args[0], nil), Member: "real"}}
		}
	case "imag":
		if len(call.Args) == 1 {
			return &CallExpr{Func: &MemberExpr{Base: c.lowerExpr(call.Args[0], nil), Member: "imag"}}
		}
	case "min", "max":
		fnName := SafeVarName(name)
		if c.lpkg != nil && c.lpkg.Pkg != nil && c.lpkg.Pkg.Scope() != nil {
			for _, pObjName := range c.lpkg.Pkg.Scope().Names() {
				obj := c.lpkg.Pkg.Scope().Lookup(pObjName)
				if c.declXName(obj, pObjName, "func") == name {
					fnName = "__x_" + name + "__"
					break
				}
			}
		}
		args := make([]Expr, len(call.Args))
		for i, a := range call.Args {
			args[i] = c.lowerExpr(a, nil)
		}
		return &CallExpr{Func: &IdentExpr{Name: fnName}, Args: args, HasDots: call.Ellipsis.IsValid()}
	}

	args := make([]Expr, len(call.Args))
	for i, a := range call.Args {
		args[i] = c.lowerExpr(a, nil)
	}
	return &CallExpr{Func: &IdentExpr{Name: SafeVarName(name)}, Args: args}
}

func (c *lowerCtx) lowerCompositeLit(cl *ast.CompositeLit, expected types.Type) Expr {
	goTy := c.typeOf(cl)
	if goTy == nil {
		goTy = expected
	}
	var xty XType
	if cl.Type != nil {
		xty = c.lowerTypeExpr(cl.Type)
	} else if goTy != nil {
		xty = c.lowerGoType(goTy)
	}

	if goTy != nil {
		switch ut := goTy.Underlying().(type) {
		case *types.Slice, *types.Array:
			if _, isArr := ut.(*types.Array); isArr && len(cl.Elts) == 0 && xty != nil {
				return &TypeMethodCallExpr{Type: xty, Method: "zero"}
			}
			var elemTy types.Type
			switch e := ut.(type) {
			case *types.Slice:
				elemTy = e.Elem()
			case *types.Array:
				elemTy = e.Elem()
			}
			hasKeyed := false
			for _, elt := range cl.Elts {
				if _, ok := elt.(*ast.KeyValueExpr); ok {
					hasKeyed = true
					break
				}
			}
			if hasKeyed {
				totalLen := 0
				if arrTy, isArr := ut.(*types.Array); isArr {
					totalLen = int(arrTy.Len())
				}
				keyed := make(map[int]Expr)
				curIdx := 0
				allConst := true
				for _, elt := range cl.Elts {
					var valExpr ast.Expr
					if kv, ok := elt.(*ast.KeyValueExpr); ok {
						tv, ok := c.info.Types[kv.Key]
						if !ok || tv.Value == nil || tv.Value.Kind() != constant.Int {
							allConst = false
							break
						}
						idxVal, ok := constant.Int64Val(tv.Value)
						if !ok || idxVal < 0 || idxVal >= 4096 {
							allConst = false
							break
						}
						curIdx = int(idxVal)
						valExpr = kv.Value
					} else {
						valExpr = elt
					}
					if curIdx >= totalLen {
						totalLen = curIdx + 1
					}
					keyed[curIdx] = c.lowerExpr(valExpr, elemTy)
					curIdx++
				}
				if allConst && totalLen > 0 && totalLen <= 4096 {
					elems := make([]Expr, totalLen)
					for idx := 0; idx < totalLen; idx++ {
						if e, ok := keyed[idx]; ok {
							elems[idx] = e
						} else {
							elems[idx] = c.zeroExprForGoType(elemTy)
						}
					}
					return &ArrayLitExpr{Type: xty, Elems: elems}
				}
			}
			elems := make([]Expr, 0, len(cl.Elts))
			for _, elt := range cl.Elts {
				if kv, ok := elt.(*ast.KeyValueExpr); ok {
					// Keyed slice/array element (sparse initializer): emit value or key:val note
					elems = append(elems, c.lowerExpr(kv.Value, elemTy))
				} else {
					elems = append(elems, c.lowerExpr(elt, elemTy))
				}
			}
			return &ArrayLitExpr{Type: xty, Elems: elems}
		case *types.Map:
			var entries []MapEntry
			for _, elt := range cl.Elts {
				if kv, ok := elt.(*ast.KeyValueExpr); ok {
					entries = append(entries, MapEntry{
						Key:   c.lowerExpr(kv.Key, ut.Key()),
						Value: c.lowerExpr(kv.Value, ut.Elem()),
					})
				}
			}
			if len(entries) == 0 && xty != nil {
				return &TypeMethodCallExpr{Type: xty, Method: "new"}
			}
			return &MapLitExpr{Entries: entries}
		case *types.Struct:
			var fields []KeyValueField
			var pos []Expr
			blankIdx := 0
			for i, elt := range cl.Elts {
				if kv, ok := elt.(*ast.KeyValueExpr); ok {
					kname := ""
					var fobj types.Object
					var fty types.Type
					if id, ok := kv.Key.(*ast.Ident); ok {
						kname = id.Name
						fobj = c.info.Uses[id]
						if fobj == nil {
							fobj = findStructField(ut, id.Name)
						}
						if fobj != nil {
							fty = fobj.Type()
						}
					}
					fields = append(fields, KeyValueField{
						Key:   c.fieldXName(fobj, kname),
						Value: c.lowerExpr(kv.Value, fty),
					})
				} else {
					if i < ut.NumFields() {
						f := ut.Field(i)
						fname := c.fieldXName(f, f.Name())
						if f.Name() == "_" {
							fname = blankFieldName(c.lowerGoType(f.Type()), blankIdx)
							blankIdx++
						}
						fields = append(fields, KeyValueField{
							Key:   fname,
							Value: c.lowerExpr(elt, f.Type()),
						})
					} else {
						pos = append(pos, c.lowerExpr(elt, nil))
					}
				}
			}
			return &RecordLitExpr{Type: xty, Fields: fields, Elems: pos}
		}
	}

	// Fallback based on syntax
	var pos []Expr
	for _, elt := range cl.Elts {
		if kv, ok := elt.(*ast.KeyValueExpr); ok {
			pos = append(pos, c.lowerExpr(kv.Value, nil))
		} else {
			pos = append(pos, c.lowerExpr(elt, nil))
		}
	}
	return &RecordLitExpr{Type: xty, Elems: pos}
}

func findStructField(st *types.Struct, name string) *types.Var {
	for i := 0; i < st.NumFields(); i++ {
		f := st.Field(i)
		if f.Name() == name {
			return f
		}
	}
	return nil
}

func (c *lowerCtx) typeOf(expr ast.Expr) types.Type {
	if expr == nil || c.info == nil {
		return nil
	}
	if tv, ok := c.info.Types[expr]; ok && tv.Type != nil {
		return tv.Type
	}
	if id, ok := expr.(*ast.Ident); ok {
		if obj := c.info.Defs[id]; obj != nil {
			return obj.Type()
		}
		if obj := c.info.Uses[id]; obj != nil {
			return obj.Type()
		}
	}
	return nil
}

func (c *lowerCtx) zeroExprForGoType(t types.Type) Expr {
	if t == nil {
		return &IdentExpr{Name: "nil"}
	}
	if _, isTP := t.(*types.TypeParam); isTP {
		return &TypeMethodCallExpr{Type: c.lowerGoType(t), Method: "zero"}
	}
	switch ut := t.Underlying().(type) {
	case *types.Basic:
		info := ut.Info()
		switch {
		case info&types.IsBoolean != 0:
			return &LitExpr{Raw: "false"}
		case info&types.IsString != 0:
			return &LitExpr{Raw: `""`}
		case info&types.IsFloat != 0:
			return &LitExpr{Raw: "0.0"}
		case info&types.IsInteger != 0:
			if t.String() == "rune" || t.String() == "untyped rune" {
				return &LitExpr{Raw: `'\0'`}
			}
			return &LitExpr{Raw: "0"}
		case info&types.IsComplex != 0:
			return &LitExpr{Raw: "0.0"}
		case ut.Kind() == types.UnsafePointer:
			return &IdentExpr{Name: "nil"}
		}
	case *types.Slice, *types.Map, *types.Pointer, *types.Interface, *types.Signature, *types.Chan:
		return &IdentExpr{Name: "nil"}
	case *types.Struct:
		return &RecordLitExpr{Type: c.lowerGoType(t)}
	}
	return &TypeMethodCallExpr{Type: c.lowerGoType(t), Method: "zero"}
}

func (c *lowerCtx) lowerTypeExpr(expr ast.Expr) XType {
	if expr == nil {
		return &NamedType{Name: "unit"}
	}
	switch t := expr.(type) {
	case *ast.ParenExpr:
		return c.lowerTypeExpr(t.X)
	case *ast.Ident:
		return c.lowerBasicOrNamedIdent(t.Name, c.info.Uses[t])
	case *ast.SelectorExpr:
		if id, ok := t.X.(*ast.Ident); ok {
			if pkgName, isPkg := c.info.Uses[id].(*types.PkgName); isPkg {
				pkgPath := pkgName.Imported().Path()
				c.usedImports[pkgPath] = true
				alias := c.pkgAliases[pkgPath]
				if alias == "" {
					alias = DefaultPkgAlias(pkgPath)
				}
				return &NamedType{Pkg: alias, Name: SafeTypeName(t.Sel.Name)}
			}
		}
		return &NamedType{Name: SafeTypeName(t.Sel.Name)}
	case *ast.StarExpr:
		return &PointerType{Elem: c.lowerTypeExpr(t.X)}
	case *ast.ArrayType:
		if t.Len == nil {
			return &SliceType{Elem: c.lowerTypeExpr(t.Elt)}
		}
		if _, isEll := t.Len.(*ast.Ellipsis); isEll {
			if goTy := c.typeOf(t); goTy != nil {
				return c.lowerGoType(goTy)
			}
		}
		lenStr := ""
		if tv, ok := c.info.Types[t.Len]; ok && tv.Value != nil {
			lenStr = tv.Value.ExactString()
		} else {
			lenStr = printExpr(c.lowerExpr(t.Len, nil))
		}
		return &FixedArrayType{Elem: c.lowerTypeExpr(t.Elt), Len: lenStr}
	case *ast.Ellipsis:
		return &SliceType{Elem: c.lowerTypeExpr(t.Elt)}
	case *ast.MapType:
		return &MapType{Key: c.lowerTypeExpr(t.Key), Val: c.lowerTypeExpr(t.Value)}
	case *ast.ChanType:
		return &ChanType{Elem: c.lowerTypeExpr(t.Value)}
	case *ast.FuncType:
		params, ret := c.lowerSignature(t, nil)
		ptypes := make([]XType, len(params))
		for i, p := range params {
			ptypes[i] = p.Type
		}
		return &FuncType{Params: ptypes, Return: ret}
	case *ast.IndexExpr:
		return &GenericType{
			Base: c.lowerTypeExpr(t.X),
			Args: []XType{c.lowerTypeExpr(t.Index)},
		}
	case *ast.IndexListExpr:
		args := make([]XType, len(t.Indices))
		for i, idx := range t.Indices {
			args[i] = c.lowerTypeExpr(idx)
		}
		return &GenericType{
			Base: c.lowerTypeExpr(t.X),
			Args: args,
		}
	case *ast.InterfaceType:
		if t.Methods == nil || len(t.Methods.List) == 0 {
			return &NamedType{Name: "any"}
		}
		ms, _, _ := c.lowerInterfaceType(t)
		return &TraitObjectType{Methods: ms}
	case *ast.UnaryExpr:
		if t.Op == token.TILDE {
			return c.lowerTypeExpr(t.X)
		}
		if goTy := c.typeOf(expr); goTy != nil {
			return c.lowerGoType(goTy)
		}
		return &NamedType{Name: "any"}
	case *ast.BinaryExpr:
		if t.Op == token.OR {
			return &UnionType{Elems: c.collectUnionTypes(t)}
		}
		if goTy := c.typeOf(expr); goTy != nil {
			return c.lowerGoType(goTy)
		}
		return &NamedType{Name: "any"}
	case *ast.StructType:
		return &AnonRecordType{Fields: c.lowerStructFields(t)}
	default:
		if goTy := c.typeOf(expr); goTy != nil {
			return c.lowerGoType(goTy)
		}
		return &NamedType{Name: "any"}
	}
}

func (c *lowerCtx) lowerBasicOrNamedIdent(name string, obj types.Object) XType {
	switch name {
	case "bool":
		return &NamedType{Name: "boolean"}
	case "string":
		return &NamedType{Name: "string"}
	case "byte":
		return &NamedType{Name: "byte"}
	case "uint8":
		return &NamedType{Name: "uint8"}
	case "uint16":
		return &NamedType{Name: "uint16"}
	case "uint32":
		return &NamedType{Name: "uint32"}
	case "uint64":
		return &NamedType{Name: "uint64"}
	case "uintptr":
		return &NamedType{Name: "uintptr"}
	case "uint":
		return &NamedType{Name: "uint"}
	case "int8":
		return &NamedType{Name: "int8"}
	case "int16":
		return &NamedType{Name: "int16"}
	case "int32":
		return &NamedType{Name: "int32"}
	case "int64":
		return &NamedType{Name: "int64"}
	case "int":
		return &NamedType{Name: "integer"}
	case "rune":
		return &NamedType{Name: "character"}
	case "float32":
		return &NamedType{Name: "float32"}
	case "float64":
		return &NamedType{Name: "float"}
	case "complex64":
		return &NamedType{Name: "complex32"}
	case "complex128":
		return &NamedType{Name: "complex64"}
	case "any":
		return &NamedType{Name: "any"}
	case "error":
		return &NamedType{Name: "Error"}
	}
	if obj != nil {
		if r, ok := c.declRenames[obj]; ok {
			return &NamedType{Name: r}
		}
		if tn, ok := obj.(*types.TypeName); ok && tn.Pkg() == nil {
			if name == "comparable" {
				return &NamedType{Name: "Comparable"}
			}
		}
	}
	return &NamedType{Name: SafeTypeName(name)}
}

func (c *lowerCtx) lowerGoType(t types.Type) XType {
	if t == nil {
		return &NamedType{Name: "unit"}
	}
	switch tt := t.(type) {
	case *types.Basic:
		if tt.Kind() == types.UnsafePointer {
			if c.pkgPath == "unsafe" {
				return &NamedType{Name: "Pointer"}
			}
			c.usedImports["unsafe"] = true
			alias := c.pkgAliases["unsafe"]
			if alias == "" {
				alias = "unsafe"
			}
			return &NamedType{Pkg: alias, Name: "Pointer"}
		}
		if name, ok := GoPrimitiveTypes[tt.Kind()]; ok {
			return &NamedType{Name: name}
		}
		return &NamedType{Name: "any"}
	case *types.Alias:
		if tt.Obj().Pkg() == nil {
			return c.lowerBasicOrNamedIdent(tt.Obj().Name(), tt.Obj())
		}
		return c.lowerNamedObj(tt.Obj(), nil)
	case *types.Named:
		if tt.Obj().Pkg() == nil {
			return c.lowerBasicOrNamedIdent(tt.Obj().Name(), tt.Obj())
		}
		var args []XType
		if ta := tt.TypeArgs(); ta != nil && ta.Len() > 0 {
			for i := 0; i < ta.Len(); i++ {
				args = append(args, c.lowerGoType(ta.At(i)))
			}
		}
		return c.lowerNamedObj(tt.Obj(), args)
	case *types.TypeParam:
		return &NamedType{Name: SafeTypeName(tt.Obj().Name())}
	case *types.Pointer:
		return &PointerType{Elem: c.lowerGoType(tt.Elem())}
	case *types.Slice:
		return &SliceType{Elem: c.lowerGoType(tt.Elem())}
	case *types.Array:
		return &FixedArrayType{Elem: c.lowerGoType(tt.Elem()), Len: fmt.Sprintf("%d", tt.Len())}
	case *types.Map:
		return &MapType{Key: c.lowerGoType(tt.Key()), Val: c.lowerGoType(tt.Elem())}
	case *types.Chan:
		return &ChanType{Elem: c.lowerGoType(tt.Elem())}
	case *types.Signature:
		var ps []XType
		if tt.Params() != nil {
			for i := 0; i < tt.Params().Len(); i++ {
				ps = append(ps, c.lowerGoType(tt.Params().At(i).Type()))
			}
		}
		var ret XType
		if tt.Results() != nil && tt.Results().Len() == 1 {
			ret = c.lowerGoType(tt.Results().At(0).Type())
		} else if tt.Results() != nil && tt.Results().Len() > 1 {
			rs := make([]XType, tt.Results().Len())
			for i := 0; i < tt.Results().Len(); i++ {
				rs[i] = c.lowerGoType(tt.Results().At(i).Type())
			}
			ret = &TupleType{Elems: rs}
		}
		return &FuncType{Params: ps, Return: ret}
	case *types.Interface:
		if tt.Empty() {
			return &NamedType{Name: "any"}
		}
		var ms []TraitMethod
		for i := 0; i < tt.NumMethods(); i++ {
			m := tt.Method(i)
			ms = append(ms, c.lowerTypesMethodSig(m.Name(), m.Type().(*types.Signature)))
		}
		return &TraitObjectType{Methods: ms}
	case *types.Struct:
		var fields []RecordField
		blankIdx := 0
		for i := 0; i < tt.NumFields(); i++ {
			f := tt.Field(i)
			ft := c.lowerGoType(f.Type())
			fname := c.fieldXName(f, f.Name())
			if f.Name() == "_" {
				fname = blankFieldName(ft, blankIdx)
				blankIdx++
			}
			fields = append(fields, RecordField{
				Exported: f.Exported(),
				Name:     fname,
				Type:     ft,
			})
		}
		return &AnonRecordType{Fields: fields}
	default:
		return &NamedType{Name: "any"}
	}
}

func (c *lowerCtx) lowerNamedObj(obj *types.TypeName, args []XType) XType {
	if obj.Pkg() == nil {
		return c.lowerBasicOrNamedIdent(obj.Name(), obj)
	}
	var base XType
	if obj.Pkg().Path() != c.pkgPath {
		p := obj.Pkg().Path()
		c.usedImports[p] = true
		alias := c.pkgAliases[p]
		if alias == "" {
			alias = DefaultPkgAlias(p)
		}
		base = &NamedType{Pkg: alias, Name: SafeTypeName(obj.Name())}
	} else {
		base = &NamedType{Name: c.declXName(obj, obj.Name(), "type")}
	}
	if len(args) > 0 {
		return &GenericType{Base: base, Args: args}
	}
	return base
}

func (c *lowerCtx) lowerTypesMethodSig(name string, sig *types.Signature) TraitMethod {
	params := []Param{}
	if sig.Params() != nil {
		for i := 0; i < sig.Params().Len(); i++ {
			p := sig.Params().At(i)
			pname := SafeVarName(p.Name())
			if pname == "" {
				pname = "_"
			}
			params = append(params, Param{
				Name: pname,
				Type: c.lowerGoType(p.Type()),
			})
		}
	}
	var ret XType
	if sig.Results() != nil && sig.Results().Len() == 1 {
		ret = c.lowerGoType(sig.Results().At(0).Type())
	} else if sig.Results() != nil && sig.Results().Len() > 1 {
		rs := make([]XType, sig.Results().Len())
		for i := 0; i < sig.Results().Len(); i++ {
			rs[i] = c.lowerGoType(sig.Results().At(i).Type())
		}
		ret = &TupleType{Elems: rs}
	}
	return TraitMethod{
		Name:   SafeMemberName(name),
		Params: params,
		Return: ret,
	}
}

// OutputPath maps Go package path to output .x file under outDir.
// Example: "cmp" -> "<outDir>/cmp.x", "encoding/hex" -> "<outDir>/encoding/hex.x".
func OutputPath(outDir, goPkg string) string {
	return filepath.Join(outDir, filepath.FromSlash(goPkg)+".x")
}

func (c *lowerCtx) castForBitClear(rhs ast.Expr, lhsTy types.Type, lowered Expr) Expr {
	if lhsTy == nil {
		return lowered
	}
	lb, isBasic := lhsTy.Underlying().(*types.Basic)
	if !isBasic {
		return lowered
	}
	rt := c.typeOf(rhs)
	_, isLit := rhs.(*ast.BasicLit)
	isConstVal := rt != nil && c.info.Types[rhs].Value != nil
	if (lb.Info()&types.IsUnsigned) != 0 && (isLit || isConstVal) {
		return &CastExpr{Type: c.lowerGoType(lhsTy), Expr: lowered}
	}
	if rt != nil {
		if rb, ok := rt.Underlying().(*types.Basic); ok && (rb.Info()&types.IsUntyped) != 0 {
			return &CastExpr{Type: c.lowerGoType(lhsTy), Expr: lowered}
		}
		if (lb.Info()&types.IsUnsigned) != 0 && !types.Identical(lhsTy, rt) {
			return &CastExpr{Type: c.lowerGoType(lhsTy), Expr: lowered}
		}
	}
	return lowered
}

func (c *lowerCtx) arraySliceTypeAnnotation(goTy types.Type, val Expr) XType {
	al, ok := val.(*ArrayLitExpr)
	if !ok || al.Type == nil || goTy == nil || len(al.Elems) == 0 {
		return nil
	}
	switch ut := goTy.Underlying().(type) {
	case *types.Array:
		return al.Type
	case *types.Slice:
		elem := ut.Elem()
		if b, ok := elem.(*types.Basic); ok {
			switch b.Kind() {
			case types.Int, types.Float64, types.String, types.Bool:
				return nil
			}
		}
		return al.Type
	}
	return nil
}

func (c *lowerCtx) localVarXName(obj types.Object, fallback string) string {
	if obj != nil {
		if r, ok := c.declRenames[obj]; ok {
			return r
		}
		if obj.Name() != "" {
			return SafeVarName(obj.Name())
		}
	}
	return SafeVarName(fallback)
}

func (c *lowerCtx) reserveFuncVarCollisions(fd *ast.FuncDecl) {
	if fd == nil {
		return
	}
	seenByX := make(map[string][]*types.Var)
	usedX := make(map[string]bool)
	addVar := func(id *ast.Ident) {
		if id == nil || id.Name == "_" {
			return
		}
		v, ok := c.info.Defs[id].(*types.Var)
		if !ok || v == nil {
			return
		}
		xn := SafeVarName(id.Name)
		usedX[xn] = true
		seenByX[xn] = append(seenByX[xn], v)
	}
	collectFields := func(fl *ast.FieldList) {
		if fl == nil {
			return
		}
		for _, f := range fl.List {
			for _, id := range f.Names {
				addVar(id)
			}
		}
	}
	collectFields(fd.Recv)
	if fd.Type != nil {
		collectFields(fd.Type.Params)
		collectFields(fd.Type.Results)
	}
	if fd.Body != nil {
		ast.Inspect(fd.Body, func(n ast.Node) bool {
			switch x := n.(type) {
			case *ast.ValueSpec:
				for _, id := range x.Names {
					addVar(id)
				}
			case *ast.AssignStmt:
				if x.Tok == token.DEFINE {
					for _, l := range x.Lhs {
						if id, ok := l.(*ast.Ident); ok {
							addVar(id)
						}
					}
				}
			case *ast.RangeStmt:
				if x.Tok == token.DEFINE {
					if id, ok := x.Key.(*ast.Ident); ok {
						addVar(id)
					}
					if id, ok := x.Value.(*ast.Ident); ok {
						addVar(id)
					}
				}
			}
			return true
		})
	}
	for xn, vars := range seenByX {
		if len(vars) <= 1 {
			continue
		}
		// Group by original Go name: only distinct Go names (e.g. `s` vs `S`, `r` vs `R`) collide due to case-normalization.
		byGoName := make(map[string][]*types.Var)
		var goNames []string
		for _, v := range vars {
			if _, ok := byGoName[v.Name()]; !ok {
				goNames = append(goNames, v.Name())
			}
			byGoName[v.Name()] = append(byGoName[v.Name()], v)
		}
		if len(goNames) <= 1 {
			continue
		}
		// Keep lowercase Go names unchanged; rename capitalized/later Go names.
		sort.Slice(goNames, func(i, j int) bool {
			li := goNames[i][0] >= 'a' && goNames[i][0] <= 'z'
			lj := goNames[j][0] >= 'a' && goNames[j][0] <= 'z'
			if li != lj {
				return li
			}
			return goNames[i] < goNames[j]
		})
		for i := 1; i < len(goNames); i++ {
			cand := xn + "_1"
			for n := 2; usedX[cand]; n++ {
				cand = fmt.Sprintf("%s_%d", xn, n)
			}
			usedX[cand] = true
			for _, v := range byGoName[goNames[i]] {
				c.declRenames[v] = cand
			}
		}
	}
}

func (c *lowerCtx) promotedSelectorBase(x ast.Expr, idx []int) Expr {
	baseExpr := c.lowerExpr(x, nil)
	if len(idx) <= 1 {
		return baseExpr
	}
	curTy := c.typeOf(x)
	for _, fieldIdx := range idx[:len(idx)-1] {
		if curTy == nil {
			break
		}
		if ptr, ok := curTy.Underlying().(*types.Pointer); ok {
			curTy = ptr.Elem()
		}
		st, ok := curTy.Underlying().(*types.Struct)
		if !ok || fieldIdx >= st.NumFields() {
			break
		}
		embField := st.Field(fieldIdx)
		baseExpr = &MemberExpr{
			Base:   baseExpr,
			Member: c.fieldXName(embField, embField.Name()),
		}
		curTy = embField.Type()
	}
	return baseExpr
}

func (c *lowerCtx) lowerPromotedMethods(ts *ast.TypeSpec) []Decl {
	if ts == nil || ts.Name == nil {
		return nil
	}
	tn, ok := c.info.Defs[ts.Name].(*types.TypeName)
	if !ok || tn == nil {
		return nil
	}
	named, ok := tn.Type().(*types.Named)
	if !ok || named == nil {
		return nil
	}
	st, ok := named.Underlying().(*types.Struct)
	if !ok || st == nil {
		return nil
	}
	hasEmbedded := false
	for i := 0; i < st.NumFields(); i++ {
		if st.Field(i).Embedded() {
			hasEmbedded = true
			break
		}
	}
	if !hasEmbedded {
		return nil
	}

	xTypeName := c.declXName(tn, ts.Name.Name, "type")
	tparams := c.lowerTypeParams(ts.TypeParams)
	var targs []XType
	for _, tp := range tparams {
		targs = append(targs, &NamedType{Name: tp.Name})
	}
	var recvBase XType = &NamedType{Name: xTypeName}
	if len(targs) > 0 {
		recvBase = &GenericType{Base: recvBase, Args: targs}
	}

	pms := types.NewMethodSet(types.NewPointer(named))
	vms := types.NewMethodSet(named)

	directX := make(map[string]bool)
	for i := 0; i < pms.Len(); i++ {
		sel := pms.At(i)
		if len(sel.Index()) == 1 {
			if fn, ok := sel.Obj().(*types.Func); ok {
				directX[c.declXName(fn, fn.Name(), "method")] = true
			}
		}
	}

	var out []Decl
	emitted := make(map[string]bool)
	for i := 0; i < pms.Len(); i++ {
		sel := pms.At(i)
		if len(sel.Index()) <= 1 {
			continue
		}
		fn, ok := sel.Obj().(*types.Func)
		if !ok || fn == nil {
			continue
		}
		if !fn.Exported() && fn.Pkg() != c.lpkg.Pkg {
			continue
		}
		sig, ok := fn.Type().(*types.Signature)
		if !ok || sig == nil || sig.TypeParams().Len() > 0 {
			continue
		}
		xMethodName := c.declXName(fn, fn.Name(), "method")
		if directX[xMethodName] || emitted[xMethodName] {
			continue
		}
		emitted[xMethodName] = true

		// Build field access chain along sel.Index()[:len-1]
		isVal := vms.Lookup(fn.Pkg(), fn.Name()) != nil
		var recvTy XType = recvBase
		if !isVal {
			recvTy = &PointerType{Elem: recvBase}
		}
		recvName := "self_recv"
		var callBase Expr = &IdentExpr{Name: recvName}
		var curTy types.Type = named
		validChain := true
		for _, fieldIdx := range sel.Index()[:len(sel.Index())-1] {
			if ptr, ok := curTy.Underlying().(*types.Pointer); ok {
				curTy = ptr.Elem()
			}
			curSt, ok := curTy.Underlying().(*types.Struct)
			if !ok || fieldIdx >= curSt.NumFields() {
				validChain = false
				break
			}
			ef := curSt.Field(fieldIdx)
			if !ef.Exported() && ef.Pkg() != c.lpkg.Pkg {
				validChain = false
				break
			}
			callBase = &MemberExpr{
				Base:   callBase,
				Member: c.fieldXName(ef, ef.Name()),
			}
			curTy = ef.Type()
		}
		if !validChain {
			continue
		}

		var params []Param
		var callArgs []Expr
		usedArg := map[string]bool{recvName: true}
		for pi := 0; pi < sig.Params().Len(); pi++ {
			pv := sig.Params().At(pi)
			pname := SafeVarName(pv.Name())
			if pname == "" || pname == "_" || usedArg[pname] {
				pname = fmt.Sprintf("p_%d", pi)
			}
			usedArg[pname] = true
			pTy := c.lowerGoType(pv.Type())
			isVar := sig.Variadic() && pi == sig.Params().Len()-1
			if isVar {
				if sl, ok := pv.Type().Underlying().(*types.Slice); ok {
					pTy = c.lowerGoType(sl.Elem())
				}
			}
			params = append(params, Param{
				Name:       pname,
				Type:       pTy,
				IsVariadic: isVar,
			})
			callArgs = append(callArgs, &IdentExpr{Name: pname})
		}

		var retTy XType
		if sig.Results().Len() == 1 {
			retTy = c.lowerGoType(sig.Results().At(0).Type())
		} else if sig.Results().Len() > 1 {
			rs := make([]XType, sig.Results().Len())
			for ri := 0; ri < sig.Results().Len(); ri++ {
				rs[ri] = c.lowerGoType(sig.Results().At(ri).Type())
			}
			retTy = &TupleType{Elems: rs}
		}

		fwdCall := &CallExpr{
			Func:    &MemberExpr{Base: callBase, Member: xMethodName},
			Args:    callArgs,
			HasDots: sig.Variadic(),
		}
		var bodyStmts []Stmt
		if sig.Results().Len() > 0 {
			bodyStmts = []Stmt{&ReturnStmt{Values: []Expr{fwdCall}}}
		} else {
			bodyStmts = []Stmt{&ExprStmt{Expr: fwdCall}}
		}

		out = append(out, &FunctionDecl{
			Exported:   ast.IsExported(fn.Name()),
			Receiver:   &Receiver{Name: recvName, Type: recvTy},
			Name:       xMethodName,
			TypeParams: tparams,
			Params:     params,
			Return:     retTy,
			Body:       &BlockStmt{Stmts: bodyStmts},
		})
	}
	return out
}

// Copyright 2026 The X Language Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

package syntax

import (
	"fmt"
	"io"
	"path"
	"strconv"
	"strings"
)

type xToken struct {
	tok  xTok
	lit  string
	bad  bool
	kind LitKind
	op   Operator
	prec int
	line uint
	col  uint
}

type xDirective struct {
	tokIdx int
	line   uint
	col    uint
	text   string
	blank  bool
}

type xParser struct {
	file  *PosBase
	base  *PosBase
	errh  ErrorHandler
	pragh PragmaHandler
	mode  Mode

	first  error
	errcnt int

	tokens     []xToken
	idx        int
	directives []xDirective
	dirIdx     int
	pragma     Pragma

	// Current token state (mirrors tokens[idx])
	tok  xTok
	lit  string
	bad  bool
	kind LitKind
	op   Operator
	prec int
	line uint
	col  uint

	fnest       int
	xnest       int
	speculative int
	pendingGt         int
	angleDepth        int
	lastLine          uint
	synthSeq          int
	stopAtPatternOr   bool
	hasSkippedTargets bool
}

func parseX(base *PosBase, src io.Reader, errh ErrorHandler, pragh PragmaHandler, mode Mode) (_ *File, first error) {
	defer func() {
		if r := recover(); r != nil {
			if err, ok := r.(Error); ok {
				first = err
				return
			}
			panic(r)
		}
	}()

	var p xParser
	p.init(base, src, errh, pragh, mode)
	f := p.parseFile()
	if p.errcnt > 0 && p.first != nil && f != nil && f.PkgName == nil {
		return nil, p.first
	}
	return f, p.first
}

func (p *xParser) init(base *PosBase, src io.Reader, errh ErrorHandler, pragh PragmaHandler, mode Mode) {
	p.file = base
	p.base = base
	p.errh = errh
	p.pragh = pragh
	p.mode = mode

	var sc xScanner
	sc.init(
		src,
		func(line, col uint, msg string) {
			p.errorAt(p.posAt(line, col), msg)
		},
		func(line, col uint, text string, blank bool) {
			p.directives = append(p.directives, xDirective{
				tokIdx: len(p.tokens),
				line:   line,
				col:    col,
				text:   text,
				blank:  blank,
			})
		},
	)

	for {
		sc.next()
		tok := xToken{
			tok:  sc.tok,
			lit:  sc.lit,
			bad:  sc.bad,
			kind: sc.kind,
			op:   sc.op,
			prec: sc.prec,
			line: sc.line,
			col:  sc.col,
		}
		p.tokens = append(p.tokens, tok)
		if sc.tok == xtEOF {
			break
		}
	}

	p.idx = 0
	p.dirIdx = 0
	p.syncCur()
}

func (p *xParser) syncCur() {
	if p.idx >= len(p.tokens) {
		last := p.tokens[len(p.tokens)-1]
		p.tok = xtEOF
		p.lit = ""
		p.bad = false
		p.kind = 0
		p.op = 0
		p.prec = 0
		p.line = last.line
		p.col = last.col
		return
	}
	t := p.tokens[p.idx]
	p.tok = t.tok
	p.lit = t.lit
	p.bad = t.bad
	p.kind = t.kind
	p.op = t.op
	p.prec = t.prec
	p.line = t.line
	p.col = t.col
}

func (p *xParser) consumeDirectivesUpTo(tokIdx int) {
	if p.pragh == nil {
		return
	}
	for p.dirIdx < len(p.directives) && p.directives[p.dirIdx].tokIdx <= tokIdx {
		d := p.directives[p.dirIdx]
		p.dirIdx++
		p.pragma = p.pragh(p.posAt(d.line, d.col), d.blank, d.text, p.pragma)
	}
}

func (p *xParser) skipDirectivesUpTo(tokIdx int) {
	for p.dirIdx < len(p.directives) && p.directives[p.dirIdx].tokIdx <= tokIdx {
		p.dirIdx++
	}
	p.pragma = nil
}

func (p *xParser) consumeDirectivesUpToCur() {
	p.consumeDirectivesUpTo(p.idx)
}

func (p *xParser) next() {
	if p.idx < len(p.tokens) {
		p.lastLine = p.tokens[p.idx].line
	}
	if p.idx < len(p.tokens)-1 {
		p.idx++
	}
	p.syncCur()
	if p.fnest > 0 || p.xnest > 0 {
		p.consumeDirectivesUpToCur()
	}
}

type xParserState struct {
	idx        int
	dirIdx     int
	pragma     Pragma
	pendingGt  int
	angleDepth int
	lastLine   uint
}

func (p *xParser) save() xParserState {
	return xParserState{p.idx, p.dirIdx, p.pragma, p.pendingGt, p.angleDepth, p.lastLine}
}

func (p *xParser) restore(st xParserState) {
	p.idx = st.idx
	p.dirIdx = st.dirIdx
	p.pragma = st.pragma
	p.pendingGt = st.pendingGt
	p.angleDepth = st.angleDepth
	p.lastLine = st.lastLine
	p.syncCur()
}

func (p *xParser) atClosingAngle() bool {
	return p.pendingGt > 0 || (p.tok == xtOp && (p.op == Gtr || p.op == Shr))
}

func (p *xParser) consumeClosingAngle() bool {
	if p.pendingGt > 0 {
		p.pendingGt--
		return true
	}
	if p.tok == xtOp && p.op == Gtr {
		p.next()
		return true
	}
	if p.tok == xtOp && p.op == Shr {
		p.next()
		p.pendingGt++
		return true
	}
	return false
}

func (p *xParser) peekTok(offset int) xToken {
	i := p.idx + offset
	if i < 0 {
		i = 0
	}
	if i >= len(p.tokens) {
		return p.tokens[len(p.tokens)-1]
	}
	return p.tokens[i]
}

func (p *xParser) posAt(line, col uint) Pos {
	return MakePos(p.base, line, col)
}

func (p *xParser) pos() Pos {
	return p.posAt(p.line, p.col)
}

func (p *xParser) errorAt(pos Pos, msg string) {
	if p.speculative > 0 {
		p.errcnt++
		return
	}
	err := Error{Pos: pos, Msg: msg}
	if p.first == nil {
		p.first = err
	}
	p.errcnt++
	if p.errh == nil {
		panic(p.first)
	}
	p.errh(err)
}

func (p *xParser) syntaxError(msg string) {
	pos := p.pos()
	if p.tok == xtEOF {
		msg = "syntax error: unexpected EOF"
	} else {
		msg = "syntax error: " + msg + " (got " + p.tok.String() + " " + fmt.Sprintf("%q", p.lit) + ")"
	}
	p.errorAt(pos, msg)
}

func (p *xParser) got(tok xTok) bool {
	if p.tok == tok {
		p.next()
		return true
	}
	return false
}

func (p *xParser) want(tok xTok) {
	if !p.got(tok) {
		p.syntaxError("expected " + tok.String())
	}
}

func (p *xParser) gotAssign() bool {
	if p.tok == xtAssign {
		p.next()
		return true
	}
	return false
}

func (p *xParser) takePragma() Pragma {
	p.consumeDirectivesUpToCur()
	prag := p.pragma
	p.pragma = nil
	return prag
}

func (p *xParser) clearPragma() {
	if p.pragma != nil {
		if p.pragh != nil {
			p.pragh(p.pos(), false, "", p.pragma)
		}
		p.pragma = nil
	}
}

func (p *xParser) newName(pos Pos, val string) *Name {
	n := new(Name)
	n.pos = pos
	n.Value = val
	return n
}

func (p *xParser) synthIdent(prefix string) string {
	p.synthSeq++
	return fmt.Sprintf("__x_%s_%d", prefix, p.synthSeq)
}

func (p *xParser) advance(follow ...xTok) {
	for p.tok != xtEOF {
		for _, f := range follow {
			if p.tok == f {
				return
			}
		}
		p.next()
	}
}

// isContextualIdent reports whether current token can be used as an identifier name.
func (p *xParser) isContextualIdent() bool {
	switch p.tok {
	case xtName, xtAlias, xtAs, xtIs, xtIn, xtWait, xtLabelKw, xtPublic, xtPrivate,
		xtType, xtStruct, xtInterface, xtExtends, xtRace, xtJump:
		return true
	}
	return false
}

func (p *xParser) isMemberName() bool {
	if p.tok == xtName {
		return true
	}
	switch p.tok {
	case xtAlias, xtAs, xtIs, xtIn, xtWait, xtLabelKw, xtPublic, xtPrivate,
		xtStruct, xtInterface, xtExtends, xtRace, xtJump, xtType, xtLoop,
		xtAndKw, xtOrKw, xtNotKw, xtModule, xtImport, xtExport, xtConst,
		xtFunction, xtDefer, xtReturn, xtBreak, xtContinue, xtIf, xtElse,
		xtWhen, xtWhile, xtFor, xtLet, xtMutable, xtTrue, xtFalse, xtNil, xtExtern, xtConcurrently:
		return true
	}
	return false
}

func (p *xParser) parseIdent(allowCtx bool) *Name {
	pos := p.pos()
	if p.tok == xtName || (allowCtx && p.isContextualIdent()) {
		val := p.lit
		p.next()
		return p.newName(pos, val)
	}
	p.syntaxError("expected identifier")
	return p.newName(pos, "_")
}

func (p *xParser) parseMemberIdent() *Name {
	pos := p.pos()
	if p.isMemberName() {
		val := p.lit
		p.next()
		return p.newName(pos, val)
	}
	p.syntaxError("expected member identifier")
	return p.newName(pos, "_")
}

func (p *xParser) skipSemi() {
	for p.tok == xtSemi {
		p.next()
	}
}

func (p *xParser) expectSemi() {
	switch p.tok {
	case xtSemi:
		p.next()
	case xtRbrace, xtRparen, xtEOF:
		// optional before closing delimiter or EOF
	default:
		if p.line > p.lastLine && p.lastLine > 0 {
			// Newline after tokens whose scanner rule doesn't set nlsemi (e.g. closing `>` of generic type alias)
			return
		}
		p.syntaxError("expected semicolon or newline")
		p.advance(xtSemi, xtRbrace, xtEOF)
		p.got(xtSemi)
	}
}

// =========================================================================
// File & Top-level Declarations
// =========================================================================

func (p *xParser) parseFile() *File {
	f := new(File)
	f.IsXFile = true
	f.pos = p.pos()

	p.consumeDirectivesUpToCur()
	p.skipSemi()

	if p.got(xtModule) {
		f.Pragma = p.takePragma()
		_, pkgName := p.parseModulePath()
		f.PkgName = p.newName(p.pos(), pkgName)
		p.expectSemi()
	} else {
		p.syntaxError("expected module declaration")
		return nil
	}

	p.skipSemi()
	for p.tok != xtEOF {
		prevIdx := p.idx
		decls := p.parseTopLevelDecl()
		f.DeclList = append(f.DeclList, decls...)
		p.skipSemi()
		if p.idx == prevIdx {
			p.next()
		}
	}

	p.consumeDirectivesUpTo(len(p.tokens))
	p.clearPragma()
	f.EOF = p.pos()
	f.HasSkippedTargets = p.hasSkippedTargets
	return f
}

func (p *xParser) parseModulePath() (importPath string, pkgName string) {
	var segs []string
	readSeg := func() string {
		if p.isMemberName() || p.tok == xtLit {
			s := p.lit
			p.next()
			return s
		}
		p.syntaxError("expected module path segment")
		return ""
	}
	segs = append(segs, readSeg())
	for {
		if p.got(xtDot) {
			segs = append(segs, readSeg())
			continue
		}
		if p.tok == xtLit && strings.HasPrefix(p.lit, ".") {
			// Handles versioned module paths like `v1.0.0` where `.0` was scanned as FloatLit
			segs = append(segs, strings.TrimPrefix(p.lit, "."))
			p.next()
			continue
		}
		break
	}

	// Map `std.unsafe` -> `"unsafe"`
	if len(segs) == 2 && segs[0] == "std" && segs[1] == "unsafe" {
		return "unsafe", "unsafe"
	}

	// Rejoin dotted directory segments like `golang` + `org` -> `golang.org`
	// and version suffix `v1` + `0` + `0` -> `v1.0.0`.
	var normalized []string
	for i := 0; i < len(segs); i++ {
		seg := segs[i]
		if seg == "golang" && i+1 < len(segs) && segs[i+1] == "org" {
			normalized = append(normalized, "golang.org")
			i++
			continue
		}
		if len(seg) > 0 && seg[0] == 'v' && i+1 < len(segs) && len(segs[i+1]) > 0 && isDecimalRune(rune(segs[i+1][0])) {
			// Join numeric/float version parts e.g. v1 + .0 + .0 or v1 + .0.0
			v := seg
			for i+1 < len(segs) && len(segs[i+1]) > 0 && (isDecimalRune(rune(segs[i+1][0])) || segs[i+1][0] == '.') {
				i++
				if segs[i][0] == '.' {
					v += segs[i]
				} else {
					v += "." + segs[i]
				}
			}
			normalized = append(normalized, v)
			continue
		}
		if len(seg) > 0 && seg[0] == '.' && len(normalized) > 0 {
			// float literal consumed leading dot like `.0`
			normalized[len(normalized)-1] += seg
			continue
		}
		normalized = append(normalized, seg)
	}

	importPath = path.Join(normalized...)
	last := normalized[len(normalized)-1]
	// Sanitize pkgName in case last is v1.0.0
	last = strings.NewReplacer(".", "_", "-", "_").Replace(last)
	return importPath, last
}

func isDecimalRune(r rune) bool {
	return '0' <= r && r <= '9'
}

func (p *xParser) parseTopLevelDecl() []Decl {
	if p.tok == xtImport {
		p.consumeDirectivesUpToCur()
		p.next()
		prag := p.takePragma()
		pos := p.pos()
		var impPath string
		if p.tok == xtLit && p.kind == StringLit {
			if uq, err := strconv.Unquote(p.lit); err == nil {
				impPath = uq
			} else {
				impPath = p.lit
			}
			p.next()
		} else {
			impPath, _ = p.parseModulePath()
		}
		var local *Name
		if p.got(xtAs) {
			if p.tok == xtDot {
				local = p.newName(p.pos(), ".")
				p.next()
			} else {
				local = p.parseIdent(true)
			}
		}
		p.expectSemi()
		d := new(ImportDecl)
		d.pos = pos
		d.Pragma = prag
		d.LocalPkgName = local
		d.Path = &BasicLit{
			Value: strconv.Quote(impPath),
			Kind:  StringLit,
			expr:  expr{node: node{pos: pos}},
		}
		return []Decl{d}
	}

	keepTarget := true
	for p.tok == xtAt {
		if !p.parseAttribute() {
			keepTarget = false
		}
		p.skipSemi()
	}

	if keepTarget {
		p.consumeDirectivesUpToCur()
	} else {
		p.skipDirectivesUpTo(p.idx)
	}

	exported := false
	if p.got(xtExport) {
		exported = true
	}

	if !keepTarget {
		// Consume the skipped declaration, discard AST and pragma.
		p.hasSkippedTargets = true
		p.pragma = nil
		_ = p.parseAfterExportDecl(exported, true)
		p.skipDirectivesUpTo(p.idx)
		return nil
	}

	return p.parseAfterExportDecl(exported, true)
}

func (p *xParser) parseAttribute() bool {
	p.want(xtAt)
	name := p.parseIdent(true)
	keep := true
	if p.got(xtLparen) {
		if name.Value == "target" {
			keep = p.parseAndEvalTargetAttr()
		} else {
			depth := 1
			for p.tok != xtEOF && depth > 0 {
				if p.tok == xtLparen {
					depth++
				} else if p.tok == xtRparen {
					depth--
				}
				p.next()
			}
		}
	}
	return keep
}

func (p *xParser) parseAfterExportDecl(exported bool, topLevel bool) []Decl {
	flag := ExportPrivate
	if !topLevel {
		flag = ExportDefault
	} else if exported {
		flag = ExportPublic
	}

	switch p.tok {
	case xtStruct:
		return []Decl{p.parseStructDecl(flag)}
	case xtInterface:
		return []Decl{p.parseInterfaceDecl(flag)}
	case xtType:
		return []Decl{p.parseTypeDecl(flag, false)}
	case xtAlias:
		return []Decl{p.parseTypeDecl(flag, true)}
	case xtConst:
		return []Decl{p.parseConstDecl(flag)}
	case xtLet:
		return []Decl{p.parseVarDecl(flag, topLevel)}
	case xtExtern:
		p.next()
		p.want(xtFunction)
		return []Decl{p.parseFuncDecl(flag, true)}
	case xtFunction:
		p.next()
		return []Decl{p.parseFuncDecl(flag, false)}
	default:
		p.syntaxError("expected declaration")
		p.advance(xtSemi, xtRbrace, xtEOF)
		p.clearPragma()
		return nil
	}
}

func (p *xParser) parseTypeParameters() []*Field {
	if p.tok != xtOp || p.op != Lss {
		return nil
	}
	p.next() // '<'
	p.angleDepth++
	defer func() { p.angleDepth-- }()
	var params []*Field
	for p.tok != xtEOF && !p.atClosingAngle() {
		pos := p.pos()
		name := p.parseIdent(true)
		var typ Expr
		if p.got(xtColon) {
			typ = p.parseConstraintType()
		} else {
			typ = p.newName(pos, "any")
		}
		params = append(params, &Field{Name: name, Type: typ, node: node{pos: pos}})
		if p.pendingGt > 0 || !p.got(xtComma) {
			break
		}
	}
	if !p.consumeClosingAngle() {
		p.syntaxError("expected '>' after type parameters")
	}
	return params
}

func (p *xParser) maybeTypeParameters() []*Field {
	if p.tok == xtOp && p.op == Lss {
		return p.parseTypeParameters()
	}
	return nil
}

// wrapConstraintTerm wraps primitive Go basic types and unnamed composite types
// in `~T` inside union constraints / type parameter constraints so named
// X newtypes (`type MyInt = integer`) satisfy `Ordered` / `<S: [E]>`.
func (p *xParser) wrapConstraintTerm(e Expr) Expr {
	switch t := e.(type) {
	case *Operation:
		if t.Op == Or {
			t.X = p.wrapConstraintTerm(t.X)
			t.Y = p.wrapConstraintTerm(t.Y)
			return t
		}
		return t
	case *SliceType, *ArrayType, *MapType, *ChanType, *FuncType, *StructType:
		return &Operation{Op: Tilde, X: e, expr: expr{node: node{pos: StartPos(e)}}}
	case *Name:
		switch t.Value {
		case "int", "int8", "int16", "int32", "int64",
			"uint", "uint8", "uint16", "uint32", "uint64", "uintptr",
			"float32", "float64", "complex64", "complex128",
			"bool", "byte", "rune", "string":
			return &Operation{Op: Tilde, X: e, expr: expr{node: node{pos: StartPos(e)}}}
		}
	}
	return e
}

func (p *xParser) parseConstraintType() Expr {
	t := p.parseType()
	return p.wrapConstraintTerm(t)
}

func (p *xParser) parseStructDecl(flag uint8) *TypeDecl {
	pos := p.pos()
	prag := p.takePragma()
	p.want(xtStruct)
	name := p.parseIdent(true)
	name.ExportFlag = flag
	tparams := p.maybeTypeParameters()
	st := p.parseStructBody()
	p.expectSemi()
	return &TypeDecl{
		Pragma:     prag,
		Name:       name,
		TParamList: tparams,
		Type:       st,
		decl:       decl{node: node{pos: pos}},
	}
}

func (p *xParser) parseStructBody() *StructType {
	pos := p.pos()
	p.want(xtLbrace)
	st := new(StructType)
	st.pos = pos

	p.skipSemi()
	for p.tok != xtRbrace && p.tok != xtEOF {
		fpos := p.pos()
		fflag := ExportPrivate
		if p.peekTok(1).tok != xtColon {
			switch {
			case p.got(xtExport), p.got(xtPublic):
				fflag = ExportPublic
			case p.got(xtPrivate):
				fflag = ExportPrivate
			}
		}
		var fname *Name
		var ftype Expr
		if p.tok == xtAnd || p.tok == xtStar || (p.tok == xtOp && p.op == Mul) || p.peekTok(1).tok != xtColon {
			ftype = p.parseType()
			setEmbeddedExportFlag(ftype, fflag)
		} else {
			fname = p.parseMemberIdent()
			fname.ExportFlag = fflag
			p.want(xtColon)
			ftype = p.parseType()
		}
		var tag *BasicLit
		if p.tok == xtLit && p.kind == StringLit {
			tag = &BasicLit{
				Value: p.lit,
				Kind:  StringLit,
				Bad:   p.bad,
				expr:  expr{node: node{pos: p.pos()}},
			}
			p.next()
		}
		st.FieldList = append(st.FieldList, &Field{
			Name: fname,
			Type: ftype,
			node: node{pos: fpos},
		})
		if tag != nil {
			for len(st.TagList) < len(st.FieldList)-1 {
				st.TagList = append(st.TagList, nil)
			}
			st.TagList = append(st.TagList, tag)
		}
		if p.tok == xtComma || p.tok == xtSemi {
			p.next()
			p.skipSemi()
		} else {
			break
		}
	}
	p.want(xtRbrace)
	return st
}

func setEmbeddedExportFlag(t Expr, flag uint8) {
	switch t := t.(type) {
	case *Name:
		t.ExportFlag = flag
	case *Operation:
		if t.Op == Mul && t.Y == nil {
			setEmbeddedExportFlag(t.X, flag)
		}
	case *SelectorExpr:
		t.Sel.ExportFlag = flag
	case *IndexExpr:
		setEmbeddedExportFlag(t.X, flag)
	}
}

func (p *xParser) parseInterfaceDecl(flag uint8) *TypeDecl {
	pos := p.pos()
	prag := p.takePragma()
	p.want(xtInterface)
	name := p.parseIdent(true)
	name.ExportFlag = flag
	tparams := p.maybeTypeParameters()

	it := new(InterfaceType)
	it.pos = p.pos()

	if p.got(xtAssign) {
		rhs := p.parseConstraintType()
		it.MethodList = append(it.MethodList, &Field{
			Name: nil,
			Type: rhs,
			node: node{pos: StartPos(rhs)},
		})
		p.expectSemi()
		return &TypeDecl{
			Pragma:     prag,
			Name:       name,
			TParamList: tparams,
			Type:       it,
			decl:       decl{node: node{pos: pos}},
		}
	}

	if p.got(xtExtends) {
		for {
			epos := p.pos()
			etyp := p.parseConstraintType()
			it.MethodList = append(it.MethodList, &Field{
				Name: nil,
				Type: etyp,
				node: node{pos: epos},
			})
			if !p.got(xtComma) {
				break
			}
		}
	}

	p.parseInterfaceMethodsInto(it)
	p.expectSemi()
	return &TypeDecl{
		Pragma:     prag,
		Name:       name,
		TParamList: tparams,
		Type:       it,
		decl:       decl{node: node{pos: pos}},
	}
}

func (p *xParser) parseInterfaceMethodsInto(it *InterfaceType) {
	p.want(xtLbrace)
	p.skipSemi()
	for p.tok != xtRbrace && p.tok != xtEOF {
		prevIdx := p.idx
		mflag := ExportPublic
		if p.peekTok(1).tok == xtFunction {
			switch {
			case p.got(xtExport), p.got(xtPublic):
				mflag = ExportPublic
			case p.got(xtPrivate):
				mflag = ExportPrivate
			}
		}
		if p.got(xtFunction) {
			mpos := p.pos()
			mname := p.parseMemberIdent()
			mname.ExportFlag = mflag
			ft := p.parseFuncSignature()
			it.MethodList = append(it.MethodList, &Field{
				Name: mname,
				Type: ft,
				node: node{pos: mpos},
			})
		} else {
			epos := p.pos()
			etyp := p.parseConstraintType()
			it.MethodList = append(it.MethodList, &Field{
				Name: nil,
				Type: etyp,
				node: node{pos: epos},
			})
		}
		if p.tok == xtComma || p.tok == xtSemi {
			p.next()
			p.skipSemi()
		} else if p.idx == prevIdx {
			p.next()
		}
	}
	p.want(xtRbrace)
}

func (p *xParser) parseTypeDecl(flag uint8, isAlias bool) *TypeDecl {
	pos := p.pos()
	prag := p.takePragma()
	p.next() // 'type' or 'alias'
	name := p.parseIdent(true)
	name.ExportFlag = flag
	tparams := p.maybeTypeParameters()
	p.want(xtAssign)
	typ := p.parseType()
	p.expectSemi()
	return &TypeDecl{
		Pragma:     prag,
		Name:       name,
		TParamList: tparams,
		Alias:      isAlias,
		Type:       typ,
		decl:       decl{node: node{pos: pos}},
	}
}

func (p *xParser) parseConstDecl(flag uint8) *ConstDecl {
	pos := p.pos()
	prag := p.takePragma()
	p.want(xtConst)
	name := p.parseIdent(true)
	name.ExportFlag = flag
	var typ Expr
	if p.got(xtColon) {
		typ = p.parseType()
	}
	p.want(xtAssign)
	val := p.parseExpr()
	p.expectSemi()
	return &ConstDecl{
		Pragma:   prag,
		NameList: []*Name{name},
		Type:     typ,
		Values:   val,
		decl:     decl{node: node{pos: pos}},
	}
}

func (p *xParser) parseVarDecl(flag uint8, topLevel bool) *VarDecl {
	pos := p.pos()
	prag := p.takePragma()
	p.want(xtLet)
	if p.got(xtLparen) {
		var names []*Name
		for p.tok != xtRparen && p.tok != xtEOF {
			mut := p.got(xtMutable)
			nm := p.parseIdent(true)
			nm.ExportFlag = flag
			nm.Mutable = mut
			names = append(names, nm)
			if !p.got(xtComma) {
				break
			}
		}
		p.want(xtRparen)
		var val Expr
		if p.gotAssign() {
			val = p.parseExprListOrTuple()
		}
		p.expectSemi()
		return &VarDecl{
			Pragma:   prag,
			NameList: names,
			Values:   val,
			decl:     decl{node: node{pos: pos}},
		}
	}
	mut := p.got(xtMutable)
	name := p.parseIdent(true)
	name.ExportFlag = flag
	name.Mutable = mut
	var typ Expr
	if p.got(xtColon) {
		typ = p.parseType()
	}
	var val Expr
	if p.gotAssign() {
		val = p.parseExpr()
	}
	if !topLevel && typ == nil && val == nil {
		p.syntaxError("local let declaration needs type or initializer")
	}
	p.expectSemi()
	return &VarDecl{
		Pragma:   prag,
		NameList: []*Name{name},
		Type:     typ,
		Values:   val,
		decl:     decl{node: node{pos: pos}},
	}
}

func (p *xParser) parseFuncDecl(flag uint8, isExtern bool) *FuncDecl {
	pos := p.pos()
	prag := p.takePragma()

	var recv *Field
	if p.tok == xtLparen {
		recv = p.parseReceiver()
		p.want(xtDot)
	}

	name := p.parseMemberIdent()
	if recv == nil {
		name.ExportFlag = flag
	} else {
		name.ExportFlag = flag
	}
	tparams := p.maybeTypeParameters()
	ft := p.parseFuncSignature()

	var body *BlockStmt
	if isExtern {
		p.expectSemi()
	} else {
		p.fnest++
		body = p.parseBlockStmt()
		p.fnest--
		if p.mode&CheckBranches != 0 && body != nil && p.errcnt == 0 {
			checkBranches(body, p.errh)
		}
		p.expectSemi()
	}

	return &FuncDecl{
		Pragma:     prag,
		Recv:       recv,
		Name:       name,
		TParamList: tparams,
		Type:       ft,
		Body:       body,
		decl:       decl{node: node{pos: pos}},
	}
}

func (p *xParser) parseReceiver() *Field {
	pos := p.pos()
	p.want(xtLparen)
	mut := p.got(xtMutable)

	// Disambiguate `(name: Type)` vs `(Type)`
	if p.isContextualIdent() && p.peekTok(1).tok == xtColon {
		rname := p.parseIdent(true)
		rname.Mutable = mut
		p.want(xtColon)
		rtyp := p.parseType()
		p.want(xtRparen)
		return &Field{Name: rname, Type: rtyp, node: node{pos: pos}}
	}

	rtyp := p.parseType()
	p.want(xtRparen)
	return &Field{Name: nil, Type: rtyp, node: node{pos: pos}}
}

func (p *xParser) parseFuncSignature() *FuncType {
	pos := p.pos()
	params := p.parseParamList()
	var results []*Field
	if p.got(xtArrow) {
		results = p.parseReturnTypes()
	}
	return &FuncType{
		ParamList:  params,
		ResultList: results,
		expr:       expr{node: node{pos: pos}},
	}
}

func (p *xParser) parseParamList() []*Field {
	p.want(xtLparen)
	var params []*Field
	for p.tok != xtRparen && p.tok != xtEOF {
		ppos := p.pos()
		mut := p.got(xtMutable)
		var pname *Name
		var ptyp Expr

		if p.isContextualIdent() && p.peekTok(1).tok == xtColon {
			pname = p.parseIdent(true)
			pname.Mutable = mut
			p.want(xtColon)
			ptyp = p.parseType()
		} else {
			ptyp = p.parseType()
		}
		if p.got(xtDots) {
			if sl, ok := ptyp.(*SliceType); ok {
				ptyp = &DotsType{Elem: sl.Elem, expr: expr{node: node{pos: sl.pos}}}
			} else {
				ptyp = &DotsType{Elem: ptyp, expr: expr{node: node{pos: StartPos(ptyp)}}}
			}
		}
		params = append(params, &Field{
			Name: pname,
			Type: ptyp,
			node: node{pos: ppos},
		})
		if !p.got(xtComma) {
			break
		}
	}
	p.want(xtRparen)
	return params
}

func (p *xParser) parseReturnTypes() []*Field {
	if p.tok == xtLparen {
		st := p.save()
		p.next() // '('
		p.speculative++
		saveErr := p.errcnt
		var fields []*Field
		for p.tok != xtRparen && p.tok != xtEOF {
			fpos := p.pos()
			var fname *Name
			if p.got(xtMutable) {
				fname = p.parseIdent(true)
				fname.Mutable = true
				p.want(xtColon)
			} else if p.isContextualIdent() && p.peekTok(1).tok == xtColon {
				fname = p.parseIdent(true)
				fname.Mutable = true
				p.want(xtColon)
			}
			ftyp := p.parseType()
			fields = append(fields, &Field{Name: fname, Type: ftyp, node: node{pos: fpos}})
			if !p.got(xtComma) {
				break
			}
		}
		matched := p.errcnt == saveErr && p.got(xtRparen) && p.tok != xtArrow
		p.speculative--
		if matched {
			return fields
		}
		p.errcnt = saveErr
		p.restore(st)
	}

	if p.tok == xtName && p.lit == "unit" && p.peekTok(1).tok != xtColonColon {
		p.next()
		return nil
	}

	tpos := p.pos()
	rt := p.parseType()
	return []*Field{{Type: rt, node: node{pos: tpos}}}
}

// =========================================================================
// Types
// =========================================================================

var xBuiltinTypeMap = map[string]string{
	"integer":    "int",
	"boolean":    "bool",
	"character":  "rune",
	"float":      "float64",
	"complex32":  "complex64",
	"complex64":  "complex128",
	"Comparable": "comparable",
}

func mapUnsafeMember(m string) string {
	switch m {
	case "sizeof", "size_of":
		return "Sizeof"
	case "offsetof", "offset_of":
		return "Offsetof"
	case "alignof", "align_of":
		return "Alignof"
	case "add":
		return "Add"
	case "slice":
		return "Slice"
	case "slice_data":
		return "SliceData"
	case "string":
		return "String"
	case "string_data":
		return "StringData"
	case "Pointer":
		return "Pointer"
	default:
		return m
	}
}

func (p *xParser) parseType() Expr {
	t := p.parseNonUnionType()
	for p.tok == xtOp && p.op == Or {
		pos := p.pos()
		p.next()
		rhs := p.parseNonUnionType()
		t = &Operation{
			Op:   Or,
			X:    t,
			Y:    rhs,
			expr: expr{node: node{pos: pos}},
		}
	}
	return t
}

func (p *xParser) parseNonUnionType() Expr {
	switch p.tok {
	case xtAnd:
		pos := p.pos()
		p.next()
		_ = p.got(xtMutable)
		elem := p.parseNonUnionType()
		return &Operation{Op: Mul, X: elem, expr: expr{node: node{pos: pos}}}

	case xtOp:
		if p.op == Mul {
			pos := p.pos()
			p.next()
			elem := p.parseNonUnionType()
			return &Operation{Op: Mul, X: elem, expr: expr{node: node{pos: pos}}}
		}
	case xtStar:
		pos := p.pos()
		p.next()
		elem := p.parseNonUnionType()
		return &Operation{Op: Mul, X: elem, expr: expr{node: node{pos: pos}}}

	case xtTilde:
		pos := p.pos()
		p.next()
		elem := p.parseNonUnionType()
		return &Operation{Op: Tilde, X: elem, expr: expr{node: node{pos: pos}}}

	case xtLbrack:
		pos := p.pos()
		p.next()
		elem := p.parseType()
		if p.got(xtSemi) {
			length := p.parseExpr()
			p.want(xtRbrack)
			return &ArrayType{Len: length, Elem: elem, expr: expr{node: node{pos: pos}}}
		}
		p.want(xtRbrack)
		return &SliceType{Elem: elem, expr: expr{node: node{pos: pos}}}

	case xtLbrace:
		pos := p.pos()
		p.next()
		key := p.parseType()
		p.want(xtColon)
		val := p.parseType()
		p.want(xtRbrace)
		return &MapType{Key: key, Value: val, expr: expr{node: node{pos: pos}}}

	case xtStruct:
		p.next()
		return p.parseStructBody()

	case xtInterface:
		pos := p.pos()
		p.next()
		it := new(InterfaceType)
		it.pos = pos
		p.parseInterfaceMethodsInto(it)
		return it

	case xtFunction:
		p.next()
		return p.parseFuncSignature()

	case xtLparen:
		// Could be `(A, B) -> Ret` or `(A) -> Ret` or parenthesized `(T)`
		return p.parseParenOrFuncType()
	}

	if p.tok == xtName || p.isContextualIdent() {
		pos := p.pos()
		name := p.lit
		p.next()

		// Special case: `unit` in non-return type position (rare, maps to `struct{}`)
		// In return position `parseReturnTypes` detects `__x_unit`.
		if name == "unit" && p.tok != xtColonColon && !(p.tok == xtOp && p.op == Lss) {
			// Check if called via parseReturnTypes vs regular type
			return &StructType{expr: expr{node: node{pos: pos}}}
		}

		// Map X Channel<T> / Channel<in T> / Channel<out T>
		if name == "Channel" && p.tok == xtOp && p.op == Lss {
			p.next() // '<'
			p.angleDepth++
			dir := ChanDir(0)
			if p.tok == xtIn {
				p.next()
				dir = SendOnly
			} else if p.tok == xtName && p.lit == "out" {
				p.next()
				dir = RecvOnly
			}
			elem := p.parseType()
			p.angleDepth--
			if !p.consumeClosingAngle() {
				p.syntaxError("expected '>' in Channel<T>")
			}
			return &ChanType{Dir: dir, Elem: elem, expr: expr{node: node{pos: pos}}}
		}

		var base Expr
		if mapped, ok := xBuiltinTypeMap[name]; ok {
			base = p.newName(pos, mapped)
		} else {
			base = p.newName(pos, name)
		}

		// Handle `pkg::Type` or nested `pkg::Sub::Type`
		for p.got(xtColonColon) {
			mpos := p.pos()
			member := p.parseMemberIdent()
			if bn, ok := base.(*Name); ok && bn.Value == "unsafe" {
				member.Value = mapUnsafeMember(member.Value)
			}
			base = &SelectorExpr{
				X:    base,
				Sel:  member,
				expr: expr{node: node{pos: mpos}},
			}
		}

		// Generic type arguments `<A, B>`
		if p.tok == xtOp && p.op == Lss {
			if targs, ok := p.tryParseTypeArgs(p.angleDepth > 0); ok {
				if len(targs) == 1 {
					base = &IndexExpr{X: base, Index: targs[0], expr: expr{node: node{pos: pos}}}
				} else if len(targs) > 1 {
					base = &IndexExpr{
						X:     base,
						Index: &ListExpr{ElemList: targs, expr: expr{node: node{pos: StartPos(targs[0])}}},
						expr:  expr{node: node{pos: pos}},
					}
				}
			}
		}
		return base
	}

	p.syntaxError("expected type")
	p.next()
	return &BadExpr{expr: expr{node: node{pos: p.pos()}}}
}

func (p *xParser) parseParenOrFuncType() Expr {
	pos := p.pos()
	st := p.save()
	p.want(xtLparen)

	// Empty params `() -> Ret`
	if p.got(xtRparen) {
		p.want(xtArrow)
		var results []*Field
		rt := p.parseReturnTypes()
		results = rt
		return &FuncType{ResultList: results, expr: expr{node: node{pos: pos}}}
	}

	// Try parsing parameter list `( [name:] T[,] ... ) -> Ret`
	p.speculative++
	saveErr := p.errcnt
	var params []*Field
	for p.tok != xtRparen && p.tok != xtEOF {
		fpos := p.pos()
		_ = p.got(xtMutable)
		var pname *Name
		if p.isContextualIdent() && p.peekTok(1).tok == xtColon {
			pname = p.parseIdent(true)
			p.want(xtColon)
		}
		ptyp := p.parseType()
		if p.got(xtDots) {
			if sl, ok := ptyp.(*SliceType); ok {
				ptyp = &DotsType{Elem: sl.Elem, expr: expr{node: node{pos: sl.pos}}}
			} else {
				ptyp = &DotsType{Elem: ptyp, expr: expr{node: node{pos: StartPos(ptyp)}}}
			}
		}
		params = append(params, &Field{Name: pname, Type: ptyp, node: node{pos: fpos}})
		if !p.got(xtComma) {
			break
		}
	}
	matched := p.errcnt == saveErr && p.got(xtRparen) && p.got(xtArrow)
	p.speculative--
	if matched {
		results := p.parseReturnTypes()
		return &FuncType{ParamList: params, ResultList: results, expr: expr{node: node{pos: pos}}}
	}

	// Otherwise parenthesized single type `(T)`
	p.errcnt = saveErr
	p.restore(st)
	p.want(xtLparen)
	inner := p.parseType()
	p.want(xtRparen)
	return &ParenExpr{X: inner, expr: expr{node: node{pos: pos}}}
}

func (p *xParser) parseTypeArguments() []Expr {
	p.next() // consume '<'
	baseGt := p.pendingGt
	p.angleDepth++
	defer func() { p.angleDepth-- }()
	var args []Expr
	for p.tok != xtEOF && !p.atClosingAngle() {
		args = append(args, p.parseType())
		if p.pendingGt > baseGt || !p.got(xtComma) {
			break
		}
	}
	if !p.consumeClosingAngle() {
		p.syntaxError("expected '>' after type arguments")
	}
	return args
}

func (p *xParser) tryParseExprTypeArgs() ([]Expr, bool) {
	return p.tryParseTypeArgs(false)
}

// tryParseTypeArgs tries to parse `<T1, T2, ...>` as generic type arguments,
// backtracking cleanly if it's actually a `<` comparison.
// When allowPendingGt is true (inside enclosing `<...>`), closing `>>` may
// leave an extra `>` pending for the outer angle bracket.
func (p *xParser) tryParseTypeArgs(allowPendingGt bool) ([]Expr, bool) {
	if p.tok != xtOp || p.op != Lss {
		return nil, false
	}
	st := p.save()
	p.next() // '<'
	p.angleDepth++
	var args []Expr

	p.speculative++
	beforeErr := p.errcnt
	for p.tok != xtEOF && !p.atClosingAngle() {
		// Quick reject tokens that cannot start a type
		switch p.tok {
		case xtName, xtAnd, xtLbrack, xtLbrace, xtLparen, xtStruct, xtInterface, xtFunction, xtTilde, xtStar:
		default:
			if !p.isContextualIdent() {
				p.speculative--
				p.restore(st)
				return nil, false
			}
		}
		t := p.parseType()
		if p.errcnt != beforeErr {
			p.errcnt = beforeErr
			p.speculative--
			p.restore(st)
			return nil, false
		}
		args = append(args, t)
		if p.pendingGt > st.pendingGt || !p.got(xtComma) {
			break
		}
	}

	if len(args) == 0 || !p.consumeClosingAngle() || (!allowPendingGt && p.pendingGt != st.pendingGt) {
		p.errcnt = beforeErr
		p.speculative--
		p.restore(st)
		return nil, false
	}
	p.angleDepth--
	p.speculative--

	// If next token unambiguously starts an expression RHS after a `>` comparison, reject!
	if p.pendingGt == st.pendingGt {
		switch p.tok {
		case xtName, xtLit, xtTrue, xtFalse, xtNil, xtNotKw, xtTilde, xtAnd:
			p.restore(st)
			return nil, false
		case xtLbrace:
			if !p.canParseCompositeBrace() {
				p.restore(st)
				return nil, false
			}
		}
	}

	return args, true
}

// =========================================================================
// Statements
// =========================================================================

func (p *xParser) parseBlockStmt() *BlockStmt {
	pos := p.pos()
	p.want(xtLbrace)
	b := new(BlockStmt)
	b.pos = pos
	p.skipSemi()
	for p.tok != xtRbrace && p.tok != xtEOF {
		if st := p.parseStmt(); st != nil {
			b.List = append(b.List, st)
		}
		p.skipSemi()
	}
	b.Rbrace = p.pos()
	p.want(xtRbrace)
	return b
}

func (p *xParser) parseStmt() Stmt {
	switch p.tok {
	case xtLbrace:
		s := p.parseBlockStmt()
		p.expectSemi()
		return s

	case xtLet:
		return p.parseLetStmt()

	case xtStruct, xtInterface, xtConst:
		decls := p.parseAfterExportDecl(false, false)
		return &DeclStmt{DeclList: decls, stmt: stmt{node: node{pos: decls[0].Pos()}}}

	case xtType, xtAlias:
		t1 := p.peekTok(1).tok
		t2 := p.peekTok(2).tok
		if t1 == xtName && (t2 == xtAssign || (t2 == xtOp && p.peekTok(2).op == Lss)) {
			decls := p.parseAfterExportDecl(false, false)
			return &DeclStmt{DeclList: decls, stmt: stmt{node: node{pos: decls[0].Pos()}}}
		}
		s := p.parseSimpleStmt()
		p.expectSemi()
		return s

	case xtReturn:
		pos := p.pos()
		p.next()
		var res Expr
		if p.tok != xtSemi && p.tok != xtRbrace && p.tok != xtEOF {
			res = p.parseReturnExprList()
		}
		p.expectSemi()
		return &ReturnStmt{Results: res, stmt: stmt{node: node{pos: pos}}}

	case xtIf:
		return p.parseIfStmt()

	case xtWhen:
		return p.parseWhenStmt()

	case xtWhile:
		pos := p.pos()
		p.next()
		cond := p.parseHeaderExpr()
		body := p.parseBlockStmt()
		p.expectSemi()
		return &ForStmt{Cond: cond, Body: body, stmt: stmt{node: node{pos: pos}}}

	case xtLoop:
		pos := p.pos()
		p.next()
		body := p.parseBlockStmt()
		p.expectSemi()
		return &ForStmt{Body: body, stmt: stmt{node: node{pos: pos}}}

	case xtFor:
		return p.parseForStmt()

	case xtBreak:
		pos := p.pos()
		p.next()
		var lbl *Name
		if p.tok == xtLabel {
			lbl = p.newName(p.pos(), p.lit)
			p.next()
		}
		p.expectSemi()
		return &BranchStmt{Tok: Break, Label: lbl, stmt: stmt{node: node{pos: pos}}}

	case xtContinue:
		pos := p.pos()
		p.next()
		var lbl *Name
		if p.tok == xtLabel {
			lbl = p.newName(p.pos(), p.lit)
			p.next()
		}
		p.expectSemi()
		return &BranchStmt{Tok: Continue, Label: lbl, stmt: stmt{node: node{pos: pos}}}

	case xtLabelKw:
		if p.peekTok(1).tok != xtLabel && p.peekTok(2).tok != xtColon {
			// Contextual use of identifier named `label` (e.g. `label = ...` or `label(...)`)
			s := p.parseSimpleStmt()
			p.expectSemi()
			return s
		}
		pos := p.pos()
		p.next()
		var lbl *Name
		if p.tok == xtLabel {
			lbl = p.newName(p.pos(), p.lit)
			p.next()
		} else {
			lbl = p.parseIdent(true)
		}
		p.want(xtColon)
		p.skipSemi()
		var target Stmt = &EmptyStmt{simpleStmt: simpleStmt{stmt: stmt{node: node{pos: p.pos()}}}}
		if p.tok != xtRbrace && p.tok != xtEOF {
			target = p.parseStmt()
			// Go-translated loops with a label (e.g. `label 'parse_extras: let x = ...; while ...`
			// or `label 'countloop: end = i + 1; while ...`) place loop init before `while`.
			// Fold single DeclStmt/AssignStmt + loop `ForStmt{Init: nil}` back into `ForStmt.Init`!
			if p.tok == xtWhile || p.tok == xtLoop || p.tok == xtFor {
				var initStmt SimpleStmt
				switch t := target.(type) {
				case *DeclStmt:
					if len(t.DeclList) == 1 {
						if vd, ok := t.DeclList[0].(*VarDecl); ok && vd.Type == nil && vd.Values != nil && len(vd.NameList) == 1 {
							initStmt = &AssignStmt{
								Op:         Def,
								Lhs:        vd.NameList[0],
								Rhs:        vd.Values,
								simpleStmt: simpleStmt{stmt: stmt{node: node{pos: vd.pos}}},
							}
						}
					}
				case *AssignStmt:
					initStmt = t
				}
				if initStmt != nil {
					p.skipSemi()
					if fs, ok := p.parseStmt().(*ForStmt); ok && fs.Init == nil {
						fs.Init = initStmt
						target = fs
					}
				}
			}
		}
		return &LabeledStmt{Label: lbl, Stmt: target, stmt: stmt{node: node{pos: pos}}}

	case xtJump:
		pos := p.pos()
		p.next()
		var lbl *Name
		if p.tok == xtLabel {
			lbl = p.newName(p.pos(), p.lit)
			p.next()
		} else {
			lbl = p.parseIdent(true)
		}
		p.expectSemi()
		return &BranchStmt{Tok: Goto, Label: lbl, stmt: stmt{node: node{pos: pos}}}

	case xtDefer:
		pos := p.pos()
		p.next()
		e := p.parseExpr()
		p.expectSemi()
		return &CallStmt{Tok: Defer, Call: e, stmt: stmt{node: node{pos: pos}}}

	case xtConcurrently:
		pos := p.pos()
		p.next()
		body := p.parseBlockStmt()
		p.expectSemi()
		if len(body.List) == 1 {
			if es, ok := body.List[0].(*ExprStmt); ok {
				if call, ok := es.X.(*CallExpr); ok {
					return &CallStmt{Tok: Go, Call: call, stmt: stmt{node: node{pos: pos}}}
				}
			}
		}
		// Wrap multi-statement block in an IIFE `go func() { ... }()`
		fn := &FuncLit{
			Type: &FuncType{expr: expr{node: node{pos: pos}}},
			Body: body,
			expr: expr{node: node{pos: pos}},
		}
		return &CallStmt{
			Tok:  Go,
			Call: &CallExpr{Fun: fn, expr: expr{node: node{pos: pos}}},
			stmt: stmt{node: node{pos: pos}},
		}

	case xtWait:
		if p.peekTok(1).tok != xtRace {
			// Function or variable named `wait`
			s := p.parseSimpleStmt()
			p.expectSemi()
			return s
		}
		return p.parseWaitRaceStmt()

	case xtSemi:
		pos := p.pos()
		p.next()
		return &EmptyStmt{simpleStmt: simpleStmt{stmt: stmt{node: node{pos: pos}}}}

	default:
		s := p.parseSimpleStmt()
		p.expectSemi()
		return s
	}
}

func (p *xParser) parseHeaderExpr() Expr {
	saved := p.xnest
	p.xnest = -1
	e := p.parseExpr()
	p.xnest = saved
	return e
}

func (p *xParser) parseLetStmt() Stmt {
	pos := p.pos()
	if p.peekTok(1).tok == xtLparen {
		// Tuple binding: `let (mutable a, b) = expr`
		p.next() // 'let'
		p.want(xtLparen)
		var lhs []Expr
		for p.tok != xtRparen && p.tok != xtEOF {
			mut := p.got(xtMutable)
			nm := p.parseIdent(true)
			nm.Mutable = mut
			lhs = append(lhs, nm)
			if !p.got(xtComma) {
				break
			}
		}
		p.want(xtRparen)
		p.want(xtAssign)
		rhs := p.parseExprListOrTuple()
		p.expectSemi()
		var lhsExpr Expr
		if len(lhs) == 1 {
			lhsExpr = lhs[0]
		} else {
			lhsExpr = &ListExpr{ElemList: lhs, expr: expr{node: node{pos: lhs[0].Pos()}}}
		}
		return &AssignStmt{
			Op:         Def,
			Lhs:        lhsExpr,
			Rhs:        rhs,
			simpleStmt: simpleStmt{stmt: stmt{node: node{pos: pos}}},
		}
	}

	d := p.parseVarDecl(ExportDefault, false)
	return &DeclStmt{DeclList: []Decl{d}, stmt: stmt{node: node{pos: pos}}}
}

func (p *xParser) parseSimpleStmt() SimpleStmt {
	lhs := p.parseExprOrParenTuple()

	switch {
	case p.gotAssign():
		rhs := p.parseExprListOrTuple()
		return &AssignStmt{
			Op:         0,
			Lhs:        unwrapParenTuple(lhs),
			Rhs:        rhs,
			simpleStmt: simpleStmt{stmt: stmt{node: node{pos: StartPos(lhs)}}},
		}
	case p.tok == xtAssignOp:
		op := p.op
		p.next()
		rhs := p.parseExpr()
		return &AssignStmt{
			Op:         op,
			Lhs:        lhs,
			Rhs:        rhs,
			simpleStmt: simpleStmt{stmt: stmt{node: node{pos: StartPos(lhs)}}},
		}
	}

	return &ExprStmt{
		X:          lhs,
		simpleStmt: simpleStmt{stmt: stmt{node: node{pos: StartPos(lhs)}}},
	}
}

func unwrapParenTuple(e Expr) Expr {
	if le, ok := e.(*ListExpr); ok {
		return le
	}
	return e
}

// parseExprOrParenTuple parses an expression; if it's a parenthesized tuple
// `(a, b, ...)` (top-level), returns *ListExpr directly so assignments can use it.
func (p *xParser) parseExprOrParenTuple() Expr {
	if p.tok == xtLparen {
		st := p.save()
		p.speculative++
		saveErr := p.errcnt
		p.next() // '('
		first := p.parseExpr()
		if p.errcnt == saveErr && p.got(xtComma) {
			elems := []Expr{first}
			for p.tok != xtRparen && p.tok != xtEOF {
				elems = append(elems, p.parseExpr())
				if !p.got(xtComma) {
					break
				}
			}
			if p.errcnt == saveErr && p.got(xtRparen) && (p.tok == xtAssign || p.tok == xtSemi || p.tok == xtRbrace || p.tok == xtEOF) {
				p.speculative--
				return &ListExpr{ElemList: elems, expr: expr{node: node{pos: first.Pos()}}}
			}
		}
		p.speculative--
		p.errcnt = saveErr
		p.restore(st)
	}
	return p.parseExpr()
}

func (p *xParser) parseExprListOrTuple() Expr {
	e := p.parseExpr()
	if le, ok := e.(*ListExpr); ok {
		return le
	}
	return e
}

func (p *xParser) parseReturnExprList() Expr {
	if p.tok == xtLparen {
		st := p.save()
		p.speculative++
		saveErr := p.errcnt
		p.next() // '('
		first := p.parseExpr()
		if p.errcnt == saveErr && p.got(xtComma) {
			elems := []Expr{first}
			for p.tok != xtRparen && p.tok != xtEOF {
				elems = append(elems, p.parseExpr())
				if !p.got(xtComma) {
					break
				}
			}
			if p.errcnt == saveErr && p.got(xtRparen) && (p.tok == xtSemi || p.tok == xtRbrace || p.tok == xtEOF) {
				p.speculative--
				return &ListExpr{ElemList: elems, expr: expr{node: node{pos: first.Pos()}}}
			}
		}
		p.speculative--
		p.errcnt = saveErr
		p.restore(st)
	}
	return p.parseExpr()
}

func (p *xParser) parseIfStmt() *IfStmt {
	pos := p.pos()
	p.want(xtIf)
	var initStmt SimpleStmt
	saved := p.xnest
	p.xnest = -1
	var cond Expr
	if p.tok == xtLet {
		initStmt = p.parseLetStmt().(SimpleStmt)
		cond = p.parseExpr()
	} else {
		cond = p.parseExpr()
	}
	p.xnest = saved
	thenBlk := p.parseBlockStmt()
	var els Stmt
	if p.got(xtElse) {
		if p.tok == xtIf {
			els = p.parseIfStmt()
		} else {
			els = p.parseBlockStmt()
			p.expectSemi()
		}
	} else {
		p.expectSemi()
	}
	return &IfStmt{
		Init: initStmt,
		Cond: cond,
		Then: thenBlk,
		Else: els,
		stmt: stmt{node: node{pos: pos}},
	}
}

func (p *xParser) parseForStmt() *ForStmt {
	pos := p.pos()
	p.want(xtFor)

	var bindings []*Name
	if p.got(xtLparen) {
		for p.tok != xtRparen && p.tok != xtEOF {
			bindings = append(bindings, p.parseIdent(true))
			if !p.got(xtComma) {
				break
			}
		}
		p.want(xtRparen)
	} else {
		bindings = append(bindings, p.parseIdent(true))
	}

	p.want(xtIn)

	saved := p.xnest
	p.xnest = -1
	startExpr, endExpr, isRange := p.parseForIterable()
	p.xnest = saved

	body := p.parseBlockStmt()
	p.expectSemi()

	if isRange {
		if lit, isLit := startExpr.(*BasicLit); isLit && lit.Kind == IntLit && lit.Value == "0" {
			// Lower `0..<end` via Go 1.22+ integer range (`for v := range end` / `for range end`)
			// so loop indices automatically inherit the exact integer type of `end` (e.g. uint32, uintptr).
			startExpr = endExpr
		} else {
			// Lower `for v in start..<end { body }` -> `for v := start; v < end; v++ { body }`
			loopVar := bindings[0]
			if loopVar.Value == "_" {
				loopVar = p.newName(loopVar.pos, p.synthIdent("for"))
			}
			loopVarUse1 := p.newName(loopVar.pos, loopVar.Value)
			loopVarUse2 := p.newName(loopVar.pos, loopVar.Value)
			return &ForStmt{
				Init: &AssignStmt{
					Op:         Def,
					Lhs:        loopVar,
					Rhs:        startExpr,
					simpleStmt: simpleStmt{stmt: stmt{node: node{pos: loopVar.pos}}},
				},
				Cond: &Operation{
					Op:   Lss,
					X:    loopVarUse1,
					Y:    endExpr,
					expr: expr{node: node{pos: endExpr.Pos()}},
				},
				Post: &AssignStmt{
					Op:         Add,
					Lhs:        loopVarUse2,
					Rhs:        nil, // Lhs++
					simpleStmt: simpleStmt{stmt: stmt{node: node{pos: loopVar.pos}}},
				},
				Body: body,
				stmt: stmt{node: node{pos: pos}},
			}
		}
	}

	// Range over collection/channel/integer/iter
	var lhs Expr
	def := false
	if len(bindings) == 1 {
		if bindings[0].Value != "_" {
			lhs = bindings[0]
			def = true
		}
	} else {
		if bindings[0].Value != "_" || bindings[1].Value != "_" {
			def = true
		}
		lhs = &ListExpr{
			ElemList: []Expr{bindings[0], bindings[1]},
			expr:     expr{node: node{pos: bindings[0].pos}},
		}
	}
	return &ForStmt{
		Init: &RangeClause{
			Lhs:        lhs,
			Def:        def,
			X:          startExpr,
			simpleStmt: simpleStmt{stmt: stmt{node: node{pos: pos}}},
		},
		Body: body,
		stmt: stmt{node: node{pos: pos}},
	}
}

func (p *xParser) parseForIterable() (start Expr, end Expr, isRange bool) {
	start = p.parseExpr()
	if p.got(xtRange) {
		end = p.parseExpr()
		return start, end, true
	}
	return start, nil, false
}

// =========================================================================
// when (switch / type switch) & wait race (select)
// =========================================================================

type xWhenArmRaw struct {
	pos      Pos
	isDefault bool
	bindVar  *Name
	patStart int
	patEnd   int // exclusive token index right before `as` or `=>`
	patsExpr []Expr
	patsType []Expr
	looksTypeSwitch bool
	body     *BlockStmt
}

func (p *xParser) parseWhenStmt() *SwitchStmt {
	pos := p.pos()
	p.want(xtWhen)

	var tag Expr
	hasTag := false
	if p.tok != xtLbrace {
		saved := p.xnest
		p.xnest = -1
		tag = p.parseExpr()
		p.xnest = saved
		p.want(xtIs)
		hasTag = true
	}

	p.want(xtLbrace)
	p.skipSemi()

	var arms []xWhenArmRaw
	isTypeSwitch := false

	for p.tok != xtRbrace && p.tok != xtEOF {
		armPos := p.pos()
		patStart := p.idx
		// Find `=>` at paren/bracket/brace depth 0 on this arm
		depth := 0
		arrowIdx := -1
		asIdx := -1
		for i := p.idx; i < len(p.tokens); i++ {
			t := p.tokens[i].tok
			if t == xtEOF {
				break
			}
			switch t {
			case xtLparen, xtLbrack, xtLbrace:
				depth++
			case xtRparen, xtRbrack, xtRbrace:
				if depth > 0 {
					depth--
				}
			case xtFatArrow:
				if depth == 0 {
					arrowIdx = i
					goto foundArrow
				}
			case xtAs:
				if depth == 0 {
					asIdx = i // keep last top-level `as` before `=>`
				}
			}
		}
	foundArrow:
		if arrowIdx < 0 {
			p.syntaxError("expected '=>' in when arm")
			p.advance(xtRbrace, xtEOF)
			break
		}

		// Determine if `asIdx` is an arm-level `as bindVar` (for type switch) vs expression cast `x as Type`
		var bindVar *Name
		patEnd := arrowIdx
		if hasTag && asIdx >= 0 && asIdx+2 == arrowIdx && p.tokens[asIdx+1].tok == xtName {
			rhsName := p.tokens[asIdx+1].lit
			// In a value/condition `when`, cast expressions end with builtin type names like `as uint`, `as string`, `as KeySizeError`.
			// Type-switch binding variable names are lowercase variables (never builtin type names and never preceded by comparison/unary op in a cast).
			if !isXBuiltinTypeName(rhsName) {
				bindVar = p.newName(p.posAt(p.tokens[asIdx+1].line, p.tokens[asIdx+1].col), rhsName)
				patEnd = asIdx
				isTypeSwitch = true
			}
		}

		var arm xWhenArmRaw
		arm.pos = armPos
		arm.bindVar = bindVar
		arm.patStart = patStart
		arm.patEnd = patEnd

		if patEnd == patStart+1 && p.tokens[patStart].tok == xtName && p.tokens[patStart].lit == "_" {
			arm.isDefault = true
			p.idx = arrowIdx
			p.syncCur()
		} else {
			if hasTag {
				// Heuristic check if patterns look unmistakably like type expressions
				if p.armLooksLikeTypeSwitch(patStart, patEnd) {
					isTypeSwitch = true
				}
			}
			// Advance to arrowIdx; we'll parse patterns properly once we know value vs type switch
			p.idx = arrowIdx
			p.syncCur()
		}

		p.want(xtFatArrow)
		arm.body = p.parseBlockStmt()
		arms = append(arms, arm)
		p.skipSemi()
	}
	rbrace := p.pos()
	p.want(xtRbrace)
	p.expectSemi()

	// Check if any arm is a literal (disqualifies non-`as` type switch heuristics).
	hasLiteralArm := false
	hasBindVar := false
	hasTypePattern := false
	for _, arm := range arms {
		if arm.bindVar != nil {
			hasBindVar = true
		}
		if !arm.isDefault {
			if p.armHasLiteral(arm.patStart, arm.patEnd) {
				hasLiteralArm = true
			}
			if p.armLooksLikeTypeSwitch(arm.patStart, arm.patEnd) {
				hasTypePattern = true
			}
		}
	}
	isTypeSwitch = hasBindVar || (hasTag && !hasLiteralArm && hasTypePattern)

	// Re-parse arm patterns accurately now that isTypeSwitch is known
	var clauses []*CaseClause
	var swVar *Name
	needSwVar := hasBindVar
	if isTypeSwitch {
		if needSwVar {
			swVar = p.newName(pos, p.synthIdent("sw"))
		}
		tag = &TypeSwitchGuard{
			Lhs:  swVar,
			X:    tag,
			expr: expr{node: node{pos: StartPos(tag)}},
		}
	}

	st := p.save()
	for _, arm := range arms {
		var cases Expr
		stmts := arm.body.List
		if !arm.isDefault {
			p.idx = arm.patStart
			p.syncCur()
			var pats []Expr
			for p.idx < arm.patEnd {
				if isTypeSwitch {
					if p.tok == xtNil {
						pats = append(pats, p.newName(p.pos(), "nil"))
						p.next()
					} else {
						pats = append(pats, p.parseNonUnionType())
					}
				} else {
					savedStop := p.stopAtPatternOr
					p.stopAtPatternOr = true
					pats = append(pats, p.parseExpr())
					p.stopAtPatternOr = savedStop
				}
				if p.idx < arm.patEnd && ((p.tok == xtOp && p.op == Or) || p.tok == xtComma) {
					p.next()
				} else {
					break
				}
			}
			if len(pats) == 1 {
				cases = pats[0]
			} else if len(pats) > 1 {
				cases = &ListExpr{ElemList: pats, expr: expr{node: node{pos: StartPos(pats[0])}}}
			}
			if isTypeSwitch && arm.bindVar != nil {
				bindDecl := &AssignStmt{
					Op:         Def,
					Lhs:        arm.bindVar,
					Rhs:        p.newName(arm.bindVar.pos, swVar.Value),
					simpleStmt: simpleStmt{stmt: stmt{node: node{pos: arm.bindVar.pos}}},
				}
				stmts = append([]Stmt{bindDecl}, stmts...)
			}
		}
		clauses = append(clauses, &CaseClause{
			Cases: cases,
			Body:  stmts,
			Colon: arm.pos,
			node:  node{pos: arm.pos},
		})
	}
	p.restore(st)

	return &SwitchStmt{
		Tag:    tag,
		Body:   clauses,
		Rbrace: rbrace,
		stmt:   stmt{node: node{pos: pos}},
	}
}

func isXBuiltinTypeName(s string) bool {
	if _, ok := xBuiltinTypeMap[s]; ok {
		return true
	}
	switch s {
	case "int8", "int16", "int32", "int64",
		"uint", "uint8", "uint16", "uint32", "uint64", "uintptr",
		"byte", "float32", "string", "any", "unit", "Error", "Channel":
		return true
	}
	return false
}

func (p *xParser) armLooksLikeTypeSwitch(patStart, patEnd int) bool {
	// Check each `|`-separated top-level pattern in [patStart, patEnd)
	depth := 0
	segStart := patStart
	for i := patStart; i <= patEnd; i++ {
		atEnd := i == patEnd
		isSep := false
		if !atEnd {
			t := p.tokens[i].tok
			switch t {
			case xtLparen, xtLbrack, xtLbrace:
				depth++
			case xtRparen, xtRbrack, xtRbrace:
				if depth > 0 {
					depth--
				}
			case xtOp:
				if depth == 0 && p.tokens[i].op == Or {
					isSep = true
				}
			}
		}
		if atEnd || isSep {
			if p.segmentIsTypePattern(segStart, i) {
				return true
			}
			segStart = i + 1
		}
	}
	return false
}

func (p *xParser) armHasLiteral(patStart, patEnd int) bool {
	for i := patStart; i < patEnd; i++ {
		switch p.tokens[i].tok {
		case xtLit, xtTrue, xtFalse:
			return true
		}
	}
	return false
}

func (p *xParser) isCamelCase(s string) bool {
	if idx := strings.LastIndex(s, "_inner"); idx > 0 {
		rest := s[idx+len("_inner"):]
		allDigits := true
		for j := 0; j < len(rest); j++ {
			if rest[j] != '_' && (rest[j] < '0' || rest[j] > '9') {
				allDigits = false
				break
			}
		}
		if allDigits {
			s = s[:idx]
		}
	}
	if len(s) < 2 || s[0] < 'A' || s[0] > 'Z' {
		return false
	}
	for i := 1; i < len(s); i++ {
		if 'a' <= s[i] && s[i] <= 'z' {
			return true
		}
	}
	return false
}

func (p *xParser) segmentIsTypePattern(s, e int) bool {
	if s >= e {
		return false
	}
	t0 := p.tokens[s]
	switch t0.tok {
	case xtStruct, xtInterface, xtFunction:
		return true
	case xtAnd:
		// `&var` (lowercase non-builtin identifier without `::`) is an address-of expression, not `&Type`.
		if s+1 < e && p.tokens[s+1].tok == xtName {
			nm := p.tokens[s+1].lit
			if !isXBuiltinTypeName(nm) && len(nm) > 0 && nm[0] >= 'a' && nm[0] <= 'z' && !(s+2 < e && p.tokens[s+2].tok == xtColonColon) {
				return false
			}
		}
		// `&Type` in type switch (`&Foo` or `&pkg::Foo`)
		return p.tokensCanParseAsTypeOnly(s, e)
	case xtLbrack:
		d := 0
		hasComma := false
		for i := s; i < e; i++ {
			if p.tokens[i].tok == xtLbrack {
				d++
			} else if p.tokens[i].tok == xtRbrack {
				d--
				if d == 0 {
					return !hasComma && i+1 == e
				}
			} else if d == 1 && p.tokens[i].tok == xtComma {
				hasComma = true
			}
		}
	case xtName:
		if isXBuiltinTypeName(t0.lit) && s+1 == e {
			return true
		}
		if s+1 == e && p.isCamelCase(t0.lit) {
			return true
		}
		// `Channel<T>`, `pkg::CamelType`, or `Generic<T>`
		if p.tokensCanParseAsTypeOnly(s, e) {
			if s+3 == e && p.tokens[s+1].tok == xtColonColon && p.isCamelCase(p.tokens[s+2].lit) {
				return true
			}
			for i := s; i < e; i++ {
				if p.tokens[i].tok == xtOp && p.tokens[i].op == Lss {
					return true
				}
			}
		}
	}
	return false
}

func (p *xParser) tokensCanParseAsTypeOnly(s, e int) bool {
	st := p.save()
	p.speculative++
	saveErr := p.errcnt
	p.idx = s
	p.syncCur()
	_ = p.parseType()
	ok := p.errcnt == saveErr && p.idx == e
	p.speculative--
	p.errcnt = saveErr
	p.restore(st)
	return ok
}

func (p *xParser) parseWaitRaceStmt() *SelectStmt {
	pos := p.pos()
	p.want(xtWait)
	p.want(xtRace)
	p.want(xtLbrace)
	p.skipSemi()

	var body []*CommClause
	for p.tok != xtRbrace && p.tok != xtEOF {
		cpos := p.pos()
		var comm SimpleStmt
		if p.tok == xtName && p.lit == "_" && p.peekTok(1).tok == xtFatArrow {
			p.next()
		} else {
			comm = p.parseSelectComm()
		}
		p.want(xtFatArrow)
		blk := p.parseBlockStmt()
		body = append(body, &CommClause{
			Comm:  comm,
			Body:  blk.List,
			Colon: cpos,
			node:  node{pos: cpos},
		})
		p.skipSemi()
	}
	rbrace := p.pos()
	p.want(xtRbrace)
	p.expectSemi()
	return &SelectStmt{
		Body:   body,
		Rbrace: rbrace,
		stmt:   stmt{node: node{pos: pos}},
	}
}

func (p *xParser) parseSelectComm() SimpleStmt {
	pos := p.pos()
	if p.got(xtLet) {
		var lhs Expr
		if p.got(xtLparen) {
			var names []Expr
			for p.tok != xtRparen && p.tok != xtEOF {
				_ = p.got(xtMutable)
				names = append(names, p.parseIdent(true))
				if !p.got(xtComma) {
					break
				}
			}
			p.want(xtRparen)
			lhs = &ListExpr{ElemList: names, expr: expr{node: node{pos: names[0].Pos()}}}
		} else {
			_ = p.got(xtMutable)
			lhs = p.parseIdent(true)
		}
		p.want(xtAssign)
		rhs := p.convertChanRecv(p.parseHeaderExpr())
		return &AssignStmt{
			Op:         Def,
			Lhs:        lhs,
			Rhs:        rhs,
			simpleStmt: simpleStmt{stmt: stmt{node: node{pos: pos}}},
		}
	}

	e := p.parseExprOrParenTuple()
	if p.gotAssign() {
		rhs := p.convertChanRecv(p.parseHeaderExpr())
		return &AssignStmt{
			Op:         0,
			Lhs:        e,
			Rhs:        rhs,
			simpleStmt: simpleStmt{stmt: stmt{node: node{pos: pos}}},
		}
	}

	if send := p.tryConvertChanSend(e); send != nil {
		return send
	}
	return &ExprStmt{
		X:          p.convertChanRecv(e),
		simpleStmt: simpleStmt{stmt: stmt{node: node{pos: pos}}},
	}
}

func (p *xParser) convertChanRecv(e Expr) Expr {
	if call, ok := e.(*CallExpr); ok && len(call.ArgList) == 0 {
		if sel, ok := call.Fun.(*SelectorExpr); ok && sel.Sel.Value == "receive" {
			return &Operation{Op: Recv, X: sel.X, expr: expr{node: node{pos: call.pos}}}
		}
	}
	return e
}

func (p *xParser) tryConvertChanSend(e Expr) *SendStmt {
	if call, ok := e.(*CallExpr); ok && len(call.ArgList) == 1 {
		if sel, ok := call.Fun.(*SelectorExpr); ok && sel.Sel.Value == "send" {
			return &SendStmt{
				Chan:       sel.X,
				Value:      call.ArgList[0],
				simpleStmt: simpleStmt{stmt: stmt{node: node{pos: call.pos}}},
			}
		}
	}
	return nil
}

// =========================================================================
// Expressions
// =========================================================================

// Precedence levels for X expressions (lowest to highest):
//  1: or (OrOr)
//  2: and (AndAnd)
//  3: == != < <= > >= (precCmp)
//  4: | (precAdd bitwise OR)
//  5: ^ (precAdd bitwise XOR)
//  6: & (precMul bitwise AND)
//  7: << >> (precMul shift)
//  8: + - (precAdd)
//  9: * / % (precMul)
// 10: as (cast)
// 11: unary (- + not ~ & *)
// 12: postfix (calls, generics, member ., index, slice)

func (p *xParser) parseExpr() Expr {
	return p.parseBinaryExpr(1)
}

// parseExprPrecedence stops before binary ops with precedence <= stopPrec.
// Used to avoid consuming `|` pattern separators in `when` value-switch arms!
func (p *xParser) parseExprPrecedence(stopPrec int) Expr {
	return p.parseBinaryExpr(stopPrec + 1)
}

func (p *xParser) curBinaryOp() (Operator, int, bool) {
	switch p.tok {
	case xtOrKw:
		return OrOr, 1, true
	case xtAndKw:
		return AndAnd, 2, true
	case xtAnd:
		return And, 6, true
	case xtStar:
		return Mul, 9, true
	case xtOp:
		switch p.op {
		case Eql, Neq, Lss, Leq, Gtr, Geq:
			return p.op, 3, true
		case Or:
			if p.stopAtPatternOr {
				return 0, 0, false
			}
			return Or, 4, true
		case Xor:
			return Xor, 5, true
		case Shl, Shr:
			return p.op, 7, true
		case Add, Sub:
			return p.op, 8, true
		case Div, Rem:
			return p.op, 9, true
		}
	}
	return 0, 0, false
}

func (p *xParser) parseBinaryExpr(minPrec int) Expr {
	lhs := p.parseCastExpr()
	for {
		op, prec, ok := p.curBinaryOp()
		if !ok || prec < minPrec {
			break
		}
		pos := p.pos()
		p.next()
		rhs := p.parseBinaryExpr(prec + 1)
		lhs = &Operation{
			Op:   op,
			X:    lhs,
			Y:    rhs,
			expr: expr{node: node{pos: pos}},
		}
	}
	return lhs
}

func (p *xParser) parseCastExpr() Expr {
	e := p.parseUnaryExpr()
	for p.tok == xtAs {
		pos := p.pos()
		p.next()
		typ := p.parseType()
		e = &CallExpr{
			Fun:     typ,
			ArgList: []Expr{e},
			expr:    expr{node: node{pos: pos}},
		}
	}
	return e
}

func (p *xParser) parseUnaryExpr() Expr {
	switch p.tok {
	case xtOp:
		if p.op == Add || p.op == Sub || p.op == Not {
			pos := p.pos()
			op := p.op
			p.next()
			x := p.parseUnaryExpr()
			return &Operation{Op: op, X: x, expr: expr{node: node{pos: pos}}}
		}
	case xtNotKw:
		pos := p.pos()
		p.next()
		x := p.parseUnaryExpr()
		return &Operation{Op: Not, X: x, expr: expr{node: node{pos: pos}}}
	case xtTilde:
		pos := p.pos()
		p.next()
		x := p.parseUnaryExpr()
		return &Operation{Op: Xor, X: x, expr: expr{node: node{pos: pos}}}
	case xtAnd:
		pos := p.pos()
		p.next()
		_ = p.got(xtMutable)
		x := p.parseUnaryExpr()
		// Special case: `&T::zero()` lowered to `*__x_new__(T)` -> rewrite `&(*__x_new__(T))` cleanly as `__x_new__(T)`!
		if op, ok := x.(*Operation); ok && op.Op == Mul {
			if call, ok := op.X.(*CallExpr); ok {
				if nm, ok := call.Fun.(*Name); ok && (nm.Value == "new" || nm.Value == "__x_new__") {
					return call
				}
			}
		}
		return &Operation{Op: And, X: x, expr: expr{node: node{pos: pos}}}
	case xtStar:
		pos := p.pos()
		p.next()
		x := p.parseUnaryExpr()
		return &Operation{Op: Mul, X: x, expr: expr{node: node{pos: pos}}}
	}
	return p.parsePostfixExpr()
}

func (p *xParser) parsePostfixExpr() Expr {
	e := p.parseAtom()
	for {
		switch {
		case p.tok == xtDot:
			pos := p.pos()
			p.next()
			sel := p.parseMemberIdent()
			// Lower `slice.clip()` and `slice.with_max_capacity(max)` right on SliceExpr!
			if se, ok := e.(*SliceExpr); ok && p.tok == xtLparen {
				if sel.Value == "clip" {
					p.next()
					p.want(xtRparen)
					se.Full = true
					se.Index[2] = se.Index[1]
					e = se
					continue
				}
				if sel.Value == "with_max_capacity" {
					p.next()
					maxArg := p.parseExpr()
					p.want(xtRparen)
					se.Full = true
					se.Index[2] = maxArg
					e = se
					continue
				}
			}
			e = &SelectorExpr{X: e, Sel: sel, expr: expr{node: node{pos: pos}}}

		case p.tok == xtLparen:
			pos := p.pos()
			// Lower `try_as<T>(x)` and `assert_as<T>(x)` if encoded via IndexExpr
			if ie, ok := e.(*IndexExpr); ok {
				if nm, ok := ie.X.(*Name); ok && (nm.Value == "try_as" || nm.Value == "assert_as") {
					args, hasDots := p.parseArgList()
					if !hasDots && len(args) == 1 {
						e = &AssertExpr{X: args[0], Type: ie.Index, expr: expr{node: node{pos: pos}}}
						continue
					}
				}
			}
			args, hasDots := p.parseArgList()
			e = &CallExpr{Fun: e, ArgList: args, HasDots: hasDots, expr: expr{node: node{pos: pos}}}

		case p.tok == xtOp && p.op == Lss:
			// Check generic instantiation `fn<A, B>` (not `a < b`)
			if targs, ok := p.tryParseExprTypeArgs(); ok {
				pos := e.Pos()
				if len(targs) == 1 {
					e = &IndexExpr{X: e, Index: targs[0], expr: expr{node: node{pos: pos}}}
				} else {
					e = &IndexExpr{
						X:     e,
						Index: &ListExpr{ElemList: targs, expr: expr{node: node{pos: StartPos(targs[0])}}},
						expr:  expr{node: node{pos: pos}},
					}
				}
				continue
			}
			return e

		case p.tok == xtLbrack:
			e = p.parseIndexOrSlice(e)

		case p.tok == xtLbrace && p.canParseCompositeBrace():
			// Type { ... } or GenericType<A> { ... }
			switch e.(type) {
			case *Name, *SelectorExpr, *IndexExpr, *StructType, *SliceType, *ArrayType, *MapType:
				e = p.parseCompositeLit(e)
				continue
			}
			return e

		default:
			return e
		}
	}
}

func (p *xParser) parseIndexOrSlice(base Expr) Expr {
	pos := p.pos()
	p.want(xtLbrack)
	saved := p.xnest
	if saved < 0 {
		p.xnest = 0
	}
	savedStop := p.stopAtPatternOr
	p.stopAtPatternOr = false
	defer func() {
		p.xnest = saved
		p.stopAtPatternOr = savedStop
	}()

	// s[..<b] or s[..b] or s[..]
	if p.got(xtRange) || p.got(xtDotDot) {
		var hi Expr
		if p.tok != xtRbrack {
			hi = p.parseExpr()
		}
		p.want(xtRbrack)
		return &SliceExpr{X: base, Index: [3]Expr{nil, hi, nil}, expr: expr{node: node{pos: pos}}}
	}

	first := p.parseExpr()
	if p.got(xtRange) || p.got(xtDotDot) {
		var hi Expr
		if p.tok != xtRbrack {
			hi = p.parseExpr()
		}
		p.want(xtRbrack)
		return &SliceExpr{X: base, Index: [3]Expr{first, hi, nil}, expr: expr{node: node{pos: pos}}}
	}
	p.want(xtRbrack)
	return &IndexExpr{X: base, Index: first, expr: expr{node: node{pos: pos}}}
}

func (p *xParser) parseArgList() ([]Expr, bool) {
	p.want(xtLparen)
	saved := p.xnest
	if saved < 0 {
		p.xnest = 0
	}
	savedStop := p.stopAtPatternOr
	p.stopAtPatternOr = false
	defer func() {
		p.xnest = saved
		p.stopAtPatternOr = savedStop
	}()

	var args []Expr
	hasDots := false
	for p.tok != xtRparen && p.tok != xtEOF {
		args = append(args, p.parseExpr())
		if p.got(xtDots) {
			hasDots = true
		}
		if !p.got(xtComma) {
			break
		}
	}
	p.want(xtRparen)
	return args, hasDots
}

func (p *xParser) parseAtom() Expr {
	switch p.tok {
	case xtLit:
		pos := p.pos()
		lit := &BasicLit{Value: p.lit, Kind: p.kind, Bad: p.bad, expr: expr{node: node{pos: pos}}}
		p.next()
		return lit

	case xtTrue, xtFalse, xtNil:
		pos := p.pos()
		nm := p.newName(pos, p.lit)
		p.next()
		return nm

	case xtFunction:
		pos := p.pos()
		p.next()
		ft := p.parseFuncSignature()
		p.fnest++
		body := p.parseBlockStmt()
		p.fnest--
		if p.mode&CheckBranches != 0 && body != nil && p.errcnt == 0 {
			checkBranches(body, p.errh)
		}
		return &FuncLit{Type: ft, Body: body, expr: expr{node: node{pos: pos}}}

	case xtStruct:
		// Anonymous struct literal `struct {}` or `struct { a: T } { a: v }`
		p.next()
		st := p.parseStructBody()
		if p.tok == xtLbrace && p.xnest >= 0 {
			return p.parseCompositeLit(st)
		}
		return &CompositeLit{Type: st, Rbrace: st.pos, expr: expr{node: node{pos: st.pos}}}

	case xtLbrack:
		// Array/slice literal `[e1, e2, ...]` or `[]`
		return p.parseArrayLiteral()

	case xtLbrace:
		// Map literal `{ k: v, ... }` or `{}`
		return p.parseMapLiteral()

	case xtLparen:
		return p.parseParenOrTypeMethodAtom()

	default:
		if p.tok == xtName || p.isContextualIdent() {
			return p.parseIdentOrStaticPath()
		}
		p.syntaxError("expected expression")
		pos := p.pos()
		p.next()
		return &BadExpr{expr: expr{node: node{pos: pos}}}
	}
}

func (p *xParser) parseIdentOrStaticPath() Expr {
	pos := p.pos()
	name := p.parseIdent(true).Value

	// Special: `Channel<T>::new(...)`
	if name == "Channel" && p.tok == xtOp && p.op == Lss {
		st := p.save()
		p.idx-- // back up to 'Channel'
		p.syncCur()
		p.speculative++
		saveErr := p.errcnt
		ct := p.parseNonUnionType()
		if p.errcnt == saveErr && p.got(xtColonColon) {
			p.speculative--
			return p.finishTypeMethodCall(pos, ct)
		}
		p.speculative--
		p.errcnt = saveErr
		p.restore(st)
	}

	var cur Expr
	if mapped, ok := xBuiltinTypeMap[name]; ok {
		cur = p.newName(pos, mapped)
	} else {
		cur = p.newName(pos, name)
	}

	// Chain `::`: pkg::Sym, pkg::Type<T>::method(...), Name::zero()
	if p.tok == xtColonColon {
		for p.got(xtColonColon) {
			mpos := p.pos()
			member := p.parseMemberIdent()
			isUnsafe := false
			if bn, ok := cur.(*Name); ok && bn.Value == "unsafe" {
				isUnsafe = true
				member.Value = mapUnsafeMember(member.Value)
			}

			// Handle `::zero()` or `Type::zero()`
			if !isUnsafe && member.Value == "zero" && p.tok == xtLparen && p.peekTok(1).tok == xtRparen {
				p.next() // '('
				p.next() // ')'
				return p.lowerZeroCall(pos, cur)
			}
			cur = &SelectorExpr{X: cur, Sel: member, expr: expr{node: node{pos: mpos}}}
		}
		// Check `pkg::Type<T>::zero()` or `pkg::Type<T>::new()`
		if p.tok == xtOp && p.op == Lss {
			if targs, ok := p.tryParseExprTypeArgs(); ok {
				if len(targs) == 1 {
					cur = &IndexExpr{X: cur, Index: targs[0], expr: expr{node: node{pos: pos}}}
				} else {
					cur = &IndexExpr{
						X:     cur,
						Index: &ListExpr{ElemList: targs, expr: expr{node: node{pos: StartPos(targs[0])}}},
						expr:  expr{node: node{pos: pos}},
					}
				}
				if p.got(xtColonColon) {
					return p.finishTypeMethodCall(pos, cur)
				}
			}
		}
		return cur
	}

	// Check `Name<T>::new(...)` / `Name<T>::zero()`
	if p.tok == xtOp && p.op == Lss {
		if targs, ok := p.tryParseExprTypeArgs(); ok {
			if len(targs) == 1 {
				cur = &IndexExpr{X: cur, Index: targs[0], expr: expr{node: node{pos: pos}}}
			} else {
				cur = &IndexExpr{
					X:     cur,
					Index: &ListExpr{ElemList: targs, expr: expr{node: node{pos: StartPos(targs[0])}}},
					expr:  expr{node: node{pos: pos}},
				}
			}
			if p.got(xtColonColon) {
				return p.finishTypeMethodCall(pos, cur)
			}
			return cur
		}
	}

	return cur
}

func (p *xParser) finishTypeMethodCall(pos Pos, ty Expr) Expr {
	method := p.parseMemberIdent()
	if method.Value == "zero" && p.tok == xtLparen && p.peekTok(1).tok == xtRparen {
		p.next()
		p.next()
		return p.lowerZeroCall(pos, ty)
	}
	if p.tok == xtLparen {
		args, hasDots := p.parseArgList()
		if lowered := p.tryLowerTypeMakeCall(pos, ty, method.Value, args); lowered != nil {
			return lowered
		}
		return &CallExpr{
			Fun:     &SelectorExpr{X: ty, Sel: method, expr: expr{node: node{pos: method.pos}}},
			ArgList: args,
			HasDots: hasDots,
			expr:    expr{node: node{pos: pos}},
		}
	}
	return &SelectorExpr{X: ty, Sel: method, expr: expr{node: node{pos: method.pos}}}
}

func (p *xParser) lowerZeroCall(pos Pos, ty Expr) Expr {
	return &Operation{
		Op: Mul,
		X: &CallExpr{
			Fun:     p.newName(pos, "__x_new__"),
			ArgList: []Expr{ty},
			expr:    expr{node: node{pos: pos}},
		},
		expr: expr{node: node{pos: pos}},
	}
}

func (p *xParser) tryLowerTypeMakeCall(pos Pos, ty Expr, method string, args []Expr) Expr {
	switch method {
	case "with_length":
		if len(args) == 1 {
			return &CallExpr{
				Fun:     p.newName(pos, "__x_make__"),
				ArgList: []Expr{ty, args[0]},
				expr:    expr{node: node{pos: pos}},
			}
		}
	case "with_capacity":
		switch ty.(type) {
		case *SliceType:
			if len(args) == 1 {
				zero := &BasicLit{Value: "0", Kind: IntLit, expr: expr{node: node{pos: pos}}}
				return &CallExpr{
					Fun:     p.newName(pos, "__x_make__"),
					ArgList: []Expr{ty, zero, args[0]},
					expr:    expr{node: node{pos: pos}},
				}
			}
		case *MapType:
			if len(args) == 1 {
				return &CallExpr{
					Fun:     p.newName(pos, "__x_make__"),
					ArgList: []Expr{ty, args[0]},
					expr:    expr{node: node{pos: pos}},
				}
			}
		}
	case "with_length_and_capacity":
		if len(args) == 2 {
			return &CallExpr{
				Fun:     p.newName(pos, "__x_make__"),
				ArgList: []Expr{ty, args[0], args[1]},
				expr:    expr{node: node{pos: pos}},
			}
		}
	case "new":
		switch ty.(type) {
		case *MapType, *ChanType, *SliceType:
			makeArgs := append([]Expr{ty}, args...)
			return &CallExpr{
				Fun:     p.newName(pos, "__x_make__"),
				ArgList: makeArgs,
				expr:    expr{node: node{pos: pos}},
			}
		}
	}
	return nil
}

func (p *xParser) parseParenOrTypeMethodAtom() Expr {
	pos := p.pos()
	st := p.save()

	// Try `(<Type>)::<method>(...)` first! Look for `(` Type `)` followed by `::`.
	p.next() // '('
	// Reset xnest inside parens
	savedX := p.xnest
	p.xnest = 0
	p.speculative++
	saveErr := p.errcnt
	ty := p.parseType()
	if p.errcnt == saveErr && p.got(xtRparen) {
		if p.got(xtColonColon) {
			p.speculative--
			p.xnest = savedX
			return p.finishTypeMethodCall(pos, ty)
		}
		if p.tok == xtLbrace {
			switch ty.(type) {
			case *ArrayType, *SliceType, *MapType:
				p.speculative--
				p.xnest = savedX
				return p.parseCompositeLit(ty)
			case *StructType:
				if p.canParseCompositeBrace() {
					p.speculative--
					p.xnest = savedX
					return p.parseCompositeLit(ty)
				}
			}
		}
	}
	p.speculative--
	p.errcnt = saveErr
	p.xnest = savedX
	p.restore(st)

	// Otherwise regular parenthesized expression `(expr)` or tuple `(e1, e2, ...)`
	p.want(xtLparen)
	saved := p.xnest
	savedStop := p.stopAtPatternOr
	p.xnest = 0
	p.stopAtPatternOr = false
	first := p.parseExpr()
	if p.got(xtComma) {
		elems := []Expr{first}
		for p.tok != xtRparen && p.tok != xtEOF {
			elems = append(elems, p.parseExpr())
			if !p.got(xtComma) {
				break
			}
		}
		p.xnest = saved
		p.stopAtPatternOr = savedStop
		p.want(xtRparen)
		return &ListExpr{ElemList: elems, expr: expr{node: node{pos: pos}}}
	}
	p.xnest = saved
	p.stopAtPatternOr = savedStop
	p.want(xtRparen)
	return &ParenExpr{X: first, expr: expr{node: node{pos: pos}}}
}

func (p *xParser) canParseCompositeBrace() bool {
	if p.xnest >= 0 {
		return true
	}
	if p.tok != xtLbrace {
		return false
	}
	// Empty `{}` followed by binary/member/stmt-open tokens is an empty struct literal
	if p.peekTok(1).tok == xtRbrace {
		switch p.peekTok(2).tok {
		case xtLbrace, xtIs, xtAndKw, xtOrKw, xtOp, xtDot, xtRparen, xtRbrack, xtComma, xtColon, xtArrow:
			return true
		}
		return false
	}
	// Inside `{ ... }`, `fieldName : expr` is a struct literal (e.g. `Point { x: 1, y: 2 }.in(r)`)
	if p.peekTok(2).tok == xtColon {
		return true
	}
	return false
}

func (p *xParser) parseCompositeLit(typ Expr) *CompositeLit {
	lpos := p.pos()
	p.want(xtLbrace)
	saved := p.xnest
	p.xnest = 0
	defer func() { p.xnest = saved }()

	cl := new(CompositeLit)
	if typ != nil {
		cl.pos = StartPos(typ)
	} else {
		cl.pos = lpos
	}
	cl.Type = typ

	p.skipSemi()
	for p.tok != xtRbrace && p.tok != xtEOF {
		// In Go CompositeLit, `{ key: val, ... }`
		elem := p.parseCompositeElem()
		if _, isKV := elem.(*KeyValueExpr); isKV {
			cl.NKeys++
		}
		cl.ElemList = append(cl.ElemList, elem)
		if p.tok == xtComma || p.tok == xtSemi {
			p.next()
			p.skipSemi()
		} else {
			break
		}
	}
	cl.Rbrace = p.pos()
	p.want(xtRbrace)
	return cl
}

func (p *xParser) parseCompositeElem() Expr {
	// If `memberName: value` in struct init
	if p.isMemberName() && p.peekTok(1).tok == xtColon {
		kpos := p.pos()
		key := p.parseMemberIdent()
		p.want(xtColon)
		val := p.parseCompositeValue()
		return &KeyValueExpr{Key: key, Value: val, expr: expr{node: node{pos: kpos}}}
	}
	exprOrKey := p.parseCompositeValue()
	if p.got(xtColon) {
		val := p.parseCompositeValue()
		return &KeyValueExpr{Key: exprOrKey, Value: val, expr: expr{node: node{pos: StartPos(exprOrKey)}}}
	}
	return exprOrKey
}

func (p *xParser) parseCompositeValue() Expr {
	if p.tok == xtLbrace {
		// Nested `{ ... }` inside typed composite literal without repeating type
		return p.parseCompositeLit(nil)
	}
	return p.parseExpr()
}

func (p *xParser) parseArrayLiteral() *CompositeLit {
	pos := p.pos()
	p.want(xtLbrack)
	saved := p.xnest
	p.xnest = 0
	defer func() { p.xnest = saved }()

	cl := new(CompositeLit)
	cl.pos = pos
	// Note: Type is nil here; Go/X types2 infers element type from target or element 0!

	p.skipSemi()
	for p.tok != xtRbrack && p.tok != xtEOF {
		elem := p.parseCompositeElem()
		if _, isKV := elem.(*KeyValueExpr); isKV {
			cl.NKeys++
		}
		cl.ElemList = append(cl.ElemList, elem)
		if p.tok == xtComma || p.tok == xtSemi {
			p.next()
			p.skipSemi()
		} else {
			break
		}
	}
	cl.Rbrace = p.pos()
	p.want(xtRbrack)
	return cl
}

func (p *xParser) parseMapLiteral() *CompositeLit {
	pos := p.pos()
	p.want(xtLbrace)
	saved := p.xnest
	p.xnest = 0
	defer func() { p.xnest = saved }()

	cl := new(CompositeLit)
	cl.pos = pos

	p.skipSemi()
	for p.tok != xtRbrace && p.tok != xtEOF {
		k := p.parseCompositeValue()
		p.want(xtColon)
		v := p.parseCompositeValue()
		cl.NKeys++
		cl.ElemList = append(cl.ElemList, &KeyValueExpr{
			Key:   k,
			Value: v,
			expr:  expr{node: node{pos: StartPos(k)}},
		})
		if p.tok == xtComma || p.tok == xtSemi {
			p.next()
			p.skipSemi()
		} else {
			break
		}
	}
	cl.Rbrace = p.pos()
	p.want(xtRbrace)
	return cl
}

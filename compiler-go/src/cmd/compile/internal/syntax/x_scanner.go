// Copyright 2026 The X Language Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

package syntax

import (
	"fmt"
	"io"
	"strings"
	"unicode"
	"unicode/utf8"
)

type xTok uint

const (
	xtEOF xTok = iota
	xtName
	xtLit
	xtLabel // 'name (lit holds name without leading ')

	xtOp       // arithmetic / cmp / bitwise / logical
	xtAssignOp // op=
	xtAssign   // =
	xtStar     // *
	xtTilde    // ~
	xtAnd      // &

	xtAt         // @
	xtLparen     // (
	xtRparen     // )
	xtLbrack     // [
	xtRbrack     // ]
	xtLbrace     // {
	xtRbrace     // }
	xtComma      // ,
	xtSemi       // ; or injected newline/EOF
	xtColon      // :
	xtColonColon // ::
	xtDot        // .
	xtDotDot     // ..
	xtRange      // ..<
	xtDots       // ...
	xtArrow      // ->
	xtFatArrow   // =>

	// Keywords
	xtAlias
	xtAndKw
	xtAs
	xtBreak
	xtConcurrently
	xtConst
	xtContinue
	xtDefer
	xtElse
	xtExport
	xtExtends
	xtExtern
	xtFalse
	xtFor
	xtFunction
	xtIf
	xtImport
	xtIn
	xtInterface
	xtIs
	xtJump
	xtLabelKw
	xtLet
	xtLoop
	xtModule
	xtMutable
	xtNil
	xtNotKw
	xtOrKw
	xtPrivate
	xtPublic
	xtRace
	xtReturn
	xtStruct
	xtTrue
	xtType
	xtWait
	xtWhen
	xtWhile
)

var xKeywords = map[string]xTok{
	"alias":        xtAlias,
	"and":          xtAndKw,
	"as":           xtAs,
	"break":        xtBreak,
	"concurrently": xtConcurrently,
	"const":        xtConst,
	"continue":     xtContinue,
	"defer":        xtDefer,
	"else":         xtElse,
	"export":       xtExport,
	"extends":      xtExtends,
	"extern":       xtExtern,
	"false":        xtFalse,
	"for":          xtFor,
	"function":     xtFunction,
	"if":           xtIf,
	"import":       xtImport,
	"in":           xtIn,
	"interface":    xtInterface,
	"is":           xtIs,
	"jump":         xtJump,
	"label":        xtLabelKw,
	"let":          xtLet,
	"loop":         xtLoop,
	"module":       xtModule,
	"mutable":      xtMutable,
	"nil":          xtNil,
	"not":          xtNotKw,
	"or":           xtOrKw,
	"private":      xtPrivate,
	"public":       xtPublic,
	"race":         xtRace,
	"return":       xtReturn,
	"struct":       xtStruct,
	"true":         xtTrue,
	"type":         xtType,
	"wait":         xtWait,
	"when":         xtWhen,
	"while":        xtWhile,
}

func (t xTok) String() string {
	switch t {
	case xtEOF:
		return "EOF"
	case xtName:
		return "identifier"
	case xtLit:
		return "literal"
	case xtLabel:
		return "label"
	case xtOp:
		return "operator"
	case xtAssignOp:
		return "assign-op"
	case xtAssign:
		return "="
	case xtStar:
		return "*"
	case xtTilde:
		return "~"
	case xtAnd:
		return "&"
	case xtAt:
		return "@"
	case xtLparen:
		return "("
	case xtRparen:
		return ")"
	case xtLbrack:
		return "["
	case xtRbrack:
		return "]"
	case xtLbrace:
		return "{"
	case xtRbrace:
		return "}"
	case xtComma:
		return ","
	case xtSemi:
		return ";"
	case xtColon:
		return ":"
	case xtColonColon:
		return "::"
	case xtDot:
		return "."
	case xtDotDot:
		return ".."
	case xtRange:
		return "..<"
	case xtDots:
		return "..."
	case xtArrow:
		return "->"
	case xtFatArrow:
		return "=>"
	}
	for k, v := range xKeywords {
		if v == t {
			return k
		}
	}
	return fmt.Sprintf("xTok(%d)", int(t))
}

type xScanner struct {
	source
	nlsemi   bool
	afterDot bool
	dirh     func(line, col uint, text string, blank bool)

	line, col uint
	blank     bool
	tok       xTok
	lit       string
	bad       bool
	kind      LitKind
	op        Operator
	prec      int
}

func (s *xScanner) init(src io.Reader, errh func(line, col uint, msg string), dirh func(line, col uint, text string, blank bool)) {
	s.source.init(src, errh)
	s.dirh = dirh
	s.nlsemi = false
}

func (s *xScanner) errorf(format string, args ...any) {
	s.error(fmt.Sprintf(format, args...))
}

func normalizeOctalZero(lit string) string {
	if !strings.Contains(lit, `\0`) {
		return lit
	}
	var b strings.Builder
	b.Grow(len(lit) + 4)
	for i := 0; i < len(lit); i++ {
		if lit[i] == '\\' && i+1 < len(lit) {
			if lit[i+1] == '\\' {
				b.WriteString(`\\`)
				i++
				continue
			}
			if lit[i+1] == '0' {
				// If NOT followed by another octal digit '0'..'7', expand \0 -> \000 for Go's strconv.Unquote
				if i+2 >= len(lit) || lit[i+2] < '0' || lit[i+2] > '7' {
					b.WriteString(`\000`)
					i++
					continue
				}
			}
		}
		b.WriteByte(lit[i])
	}
	return b.String()
}

func (s *xScanner) setLit(kind LitKind, ok bool) {
	s.nlsemi = true
	s.tok = xtLit
	lit := string(s.segment())
	if kind == RuneLit || kind == StringLit {
		lit = normalizeOctalZero(lit)
	}
	s.lit = lit
	s.bad = !ok
	s.kind = kind
}

// peekByte peeks the next unread byte in the source buffer without advancing,
// filling the buffer if needed. Returns -1 at EOF.
func (s *xScanner) peekByte() int {
	if s.r >= s.e {
		if s.ioerr != nil {
			return -1
		}
		s.fill()
		if s.r >= s.e {
			return -1
		}
	}
	return int(s.buf[s.r])
}

func (s *xScanner) next() {
	nlsemi := s.nlsemi
	afterDot := s.afterDot
	s.nlsemi = false
	s.afterDot = false

redo:
	s.stop()
	startLine, startCol := s.pos()
	for s.ch == ' ' || s.ch == '\t' || (s.ch == '\n' && !nlsemi) || s.ch == '\r' {
		s.nextch()
	}

	s.line, s.col = s.pos()
	s.blank = s.line > startLine || startCol == colbase
	s.start()

	if isLetter(s.ch) || (s.ch >= utf8.RuneSelf && s.atIdentChar(true)) {
		s.nextch()
		s.ident(afterDot)
		return
	}

	switch s.ch {
	case -1:
		if nlsemi {
			s.lit = "EOF"
			s.tok = xtSemi
			return
		}
		s.tok = xtEOF

	case '\n':
		s.nextch()
		s.lit = "newline"
		s.tok = xtSemi

	case '0', '1', '2', '3', '4', '5', '6', '7', '8', '9':
		s.number(false)

	case '"':
		s.stdString()

	case '`':
		s.rawString()

	case '\'':
		s.charOrLabel()

	case '@':
		s.nextch()
		s.tok = xtAt

	case '(':
		s.nextch()
		s.tok = xtLparen

	case '[':
		s.nextch()
		s.tok = xtLbrack

	case '{':
		s.nextch()
		s.tok = xtLbrace

	case ',':
		s.nextch()
		s.tok = xtComma

	case ';':
		s.nextch()
		s.lit = "semicolon"
		s.tok = xtSemi

	case ')':
		s.nextch()
		s.nlsemi = true
		s.tok = xtRparen

	case ']':
		s.nextch()
		s.nlsemi = true
		s.tok = xtRbrack

	case '}':
		s.nextch()
		s.nlsemi = true
		s.tok = xtRbrace

	case ':':
		s.nextch()
		if s.ch == ':' {
			s.nextch()
			s.afterDot = true
			s.tok = xtColonColon
			return
		}
		s.tok = xtColon

	case '.':
		s.nextch()
		if isDecimal(s.ch) {
			s.number(true)
			return
		}
		if s.ch == '.' {
			s.nextch()
			if s.ch == '<' {
				s.nextch()
				s.tok = xtRange
				return
			}
			if s.ch == '.' {
				s.nextch()
				s.nlsemi = true // '...' can end variadic parameter type
				s.tok = xtDots
				return
			}
			s.nlsemi = true // '..' in s[a..]
			s.tok = xtDotDot
			return
		}
		s.afterDot = true
		s.tok = xtDot

	case '+':
		s.nextch()
		s.op, s.prec = Add, precAdd
		if s.ch == '=' {
			s.nextch()
			s.tok = xtAssignOp
			return
		}
		s.tok = xtOp

	case '-':
		s.nextch()
		if s.ch == '>' {
			s.nextch()
			s.tok = xtArrow
			return
		}
		s.op, s.prec = Sub, precAdd
		if s.ch == '=' {
			s.nextch()
			s.tok = xtAssignOp
			return
		}
		s.tok = xtOp

	case '*':
		s.nextch()
		s.op, s.prec = Mul, precMul
		if s.ch == '=' {
			s.nextch()
			s.tok = xtAssignOp
			return
		}
		s.tok = xtStar

	case '/':
		s.nextch()
		if s.ch == '/' {
			s.nextch()
			s.lineComment()
			goto redo
		}
		if s.ch == '*' {
			s.nextch()
			s.fullComment()
			if line, _ := s.pos(); line > s.line && nlsemi {
				s.lit = "newline"
				s.tok = xtSemi
				return
			}
			goto redo
		}
		s.op, s.prec = Div, precMul
		if s.ch == '=' {
			s.nextch()
			s.tok = xtAssignOp
			return
		}
		s.tok = xtOp

	case '%':
		s.nextch()
		s.op, s.prec = Rem, precMul
		if s.ch == '=' {
			s.nextch()
			s.tok = xtAssignOp
			return
		}
		s.tok = xtOp

	case '^':
		s.nextch()
		s.op, s.prec = Xor, precAdd
		if s.ch == '=' {
			s.nextch()
			s.tok = xtAssignOp
			return
		}
		s.tok = xtOp

	case '<':
		s.nextch()
		if s.ch == '=' {
			s.nextch()
			s.op, s.prec = Leq, precCmp
			s.tok = xtOp
			return
		}
		if s.ch == '<' {
			s.nextch()
			s.op, s.prec = Shl, precMul
			if s.ch == '=' {
				s.nextch()
				s.tok = xtAssignOp
				return
			}
			s.tok = xtOp
			return
		}
		s.op, s.prec = Lss, precCmp
		s.tok = xtOp

	case '>':
		s.nextch()
		if s.ch == '=' {
			s.nextch()
			s.op, s.prec = Geq, precCmp
			s.tok = xtOp
			return
		}
		if s.ch == '>' {
			s.nextch()
			s.op, s.prec = Shr, precMul
			if s.ch == '=' {
				s.nextch()
				s.tok = xtAssignOp
				return
			}
			s.tok = xtOp
			return
		}
		s.op, s.prec = Gtr, precCmp
		s.tok = xtOp

	case '=':
		s.nextch()
		if s.ch == '=' {
			s.nextch()
			s.op, s.prec = Eql, precCmp
			s.tok = xtOp
			return
		}
		if s.ch == '>' {
			s.nextch()
			s.tok = xtFatArrow
			return
		}
		s.tok = xtAssign

	case '!':
		s.nextch()
		if s.ch == '=' {
			s.nextch()
			s.op, s.prec = Neq, precCmp
			s.tok = xtOp
			return
		}
		s.op = Not
		s.tok = xtOp

	case '~':
		s.nextch()
		s.op = Xor // unary bitwise complement in X; converted to ^x in AST
		s.tok = xtTilde

	case '&':
		s.nextch()
		s.op, s.prec = And, precMul
		if s.ch == '=' {
			s.nextch()
			s.tok = xtAssignOp
			return
		}
		s.tok = xtAnd

	case '|':
		s.nextch()
		s.op, s.prec = Or, precAdd
		if s.ch == '=' {
			s.nextch()
			s.tok = xtAssignOp
			return
		}
		s.tok = xtOp

	default:
		s.errorf("unexpected character %#U", s.ch)
		s.nextch()
		goto redo
	}
}

func (s *xScanner) atIdentChar(first bool) bool {
	switch {
	case unicode.IsLetter(s.ch) || s.ch == '_':
		// ok
	case unicode.IsDigit(s.ch):
		if first {
			return false
		}
	case s.ch >= utf8.RuneSelf:
		if first {
			s.errorf("invalid identifier character %#U", s.ch)
		}
		return false
	default:
		return false
	}
	return true
}

func (s *xScanner) ident(afterDot bool) {
	for isLetter(s.ch) || isDecimal(s.ch) {
		s.nextch()
	}
	if s.ch >= utf8.RuneSelf {
		for s.atIdentChar(false) {
			s.nextch()
		}
	}

	lit := string(s.segment())
	if kw, ok := xKeywords[lit]; ok {
		s.tok = kw
		s.lit = lit
		if afterDot {
			// Member or module path segment like `pkg.alias` or `x.in` can end a line/stmt.
			s.nlsemi = true
			return
		}
		switch kw {
		case xtBreak, xtContinue, xtReturn, xtTrue, xtFalse, xtNil,
			xtAlias, xtPublic, xtPrivate, xtType, xtJump,
			xtIn, xtLabelKw, xtWait, xtRace, xtAs, xtIs:
			s.nlsemi = true
		}
		return
	}
	s.nlsemi = true
	s.tok = xtName
	s.lit = lit
}

// charOrLabel scans either a character literal `'x'` or a label `'outer` / `'l`.
func (s *xScanner) charOrLabel() {
	s.nextch() // consume opening '

	// Check for label: '[A-Za-z_][A-Za-z0-9_]* NOT followed by closing '
	// (Note: `'l'` with closing quote is a char literal; `'l:` or `'outer` is a label).
	if (isLetter(s.ch) || s.ch == '_') && s.peekByte() != '\'' {
		s.nextch()
		for isLetter(s.ch) || isDecimal(s.ch) {
			s.nextch()
		}
		if s.ch != '\'' {
			seg := string(s.segment())
			s.lit = strings.TrimPrefix(seg, "'")
			s.tok = xtLabel
			s.nlsemi = true
			return
		}
		// It actually ended with ' after >1 ident chars (invalid char lit, fall through)
		s.error("more than one character in char literal")
		s.nextch()
		s.setLit(RuneLit, false)
		return
	}

	// Otherwise, scan character literal
	ok := true
	n := 0
	for {
		if s.ch == '\'' {
			if ok {
				if n == 0 {
					s.error("empty rune literal or unescaped '")
					ok = false
				} else if n != 1 {
					s.error("more than one character in rune literal")
					ok = false
				}
			}
			s.nextch()
			break
		}
		if s.ch == '\\' {
			s.nextch()
			if !s.escape('\'') {
				ok = false
			}
			n++
			continue
		}
		if s.ch == '\n' {
			if ok {
				s.error("newline in rune literal")
				ok = false
			}
			break
		}
		if s.ch < 0 {
			if ok {
				s.error("rune literal not terminated")
				ok = false
			}
			break
		}
		s.nextch()
		n++
	}
	s.setLit(RuneLit, ok)
}

func (s *xScanner) stdString() {
	ok := true
	s.nextch()
	for {
		if s.ch == '"' {
			s.nextch()
			break
		}
		if s.ch == '\\' {
			s.nextch()
			if !s.escape('"') {
				ok = false
			}
			continue
		}
		if s.ch == '\n' {
			s.error("newline in string")
			ok = false
			break
		}
		if s.ch < 0 {
			s.error("string not terminated")
			ok = false
			break
		}
		s.nextch()
	}
	s.setLit(StringLit, ok)
}

func (s *xScanner) rawString() {
	ok := true
	s.nextch()
	for {
		if s.ch == '`' {
			s.nextch()
			break
		}
		if s.ch < 0 {
			s.error("raw string not terminated")
			ok = false
			break
		}
		s.nextch()
	}
	s.setLit(StringLit, ok)
}

func (s *xScanner) escape(quote rune) bool {
	var n int
	var base, max uint32

	switch s.ch {
	case quote, 'a', 'b', 'f', 'n', 'r', 't', 'v', '\\':
		s.nextch()
		return true
	case '0', '1', '2', '3', '4', '5', '6', '7':
		if s.ch == '0' {
			nb := s.peekByte()
			if nb < '0' || nb > '7' {
				// Accept X's `\0` shorthand (normalized to `\000` in setLit)
				s.nextch()
				return true
			}
		}
		n, base, max = 3, 8, 255
	case 'x':
		s.nextch()
		n, base, max = 2, 16, 255
	case 'u':
		s.nextch()
		n, base, max = 4, 16, unicode.MaxRune
	case 'U':
		s.nextch()
		n, base, max = 8, 16, unicode.MaxRune
	default:
		if s.ch < 0 {
			return true
		}
		s.error("unknown escape")
		return false
	}

	var x uint32
	for i := n; i > 0; i-- {
		if s.ch < 0 {
			return true
		}
		d := base
		if isDecimal(s.ch) {
			d = uint32(s.ch) - '0'
		} else if 'a' <= lower(s.ch) && lower(s.ch) <= 'f' {
			d = uint32(lower(s.ch)) - 'a' + 10
		}
		if d >= base {
			s.errorf("invalid character %q in %s escape", s.ch, map[uint32]string{8: "octal", 16: "hexadecimal"}[base])
			return false
		}
		x = x*base + d
		s.nextch()
	}
	if x > max && base == 8 {
		s.errorf("octal escape value %d > 255", x)
		return false
	}
	if x > max || (0xD800 <= x && x < 0xE000) {
		s.error("escape is invalid Unicode code point")
		return false
	}
	return true
}

func (s *xScanner) number(seenPoint bool) {
	ok := true
	kind := IntLit
	base := 10
	prefix := rune(0)
	digsep := 0
	invalid := -1

	if !seenPoint {
		if s.ch == '0' {
			s.nextch()
			switch lower(s.ch) {
			case 'x':
				s.nextch()
				base, prefix = 16, 'x'
			case 'o':
				s.nextch()
				base, prefix = 8, 'o'
			case 'b':
				s.nextch()
				base, prefix = 2, 'b'
			default:
				base, prefix = 8, '0'
				digsep = 1
			}
		}
		digsep |= s.digits(base, &invalid)
		// Only treat '.' as decimal point if NOT followed by another '.' (avoid eating 0..< or 1..!)
		if s.ch == '.' && s.peekByte() != '.' {
			if prefix == 'o' || prefix == 'b' {
				s.errorf("invalid radix point in %s literal", prefixName(prefix))
				ok = false
			}
			s.nextch()
			kind = FloatLit
			seenPoint = true
		}
	}

	if seenPoint {
		kind = FloatLit
		digsep |= s.digits(base, &invalid)
	}

	if digsep&1 == 0 && ok {
		s.errorf("%s literal has no digits", prefixName(prefix))
		ok = false
	}

	if e := lower(s.ch); e == 'e' || e == 'p' {
		if ok {
			switch {
			case e == 'e' && prefix != 0 && prefix != '0':
				s.errorf("%q exponent requires decimal mantissa", s.ch)
				ok = false
			case e == 'p' && prefix != 'x':
				s.errorf("%q exponent requires hexadecimal mantissa", s.ch)
				ok = false
			}
		}
		s.nextch()
		kind = FloatLit
		if s.ch == '+' || s.ch == '-' {
			s.nextch()
		}
		ds := s.digits(10, &invalid)
		digsep |= ds
		if ds&1 == 0 && ok {
			s.error("exponent has no digits")
			ok = false
		}
	} else if prefix == 'x' && kind == FloatLit && ok {
		s.error("hexadecimal mantissa requires a 'p' exponent")
		ok = false
	}

	if s.ch == 'i' {
		kind = ImagLit
		s.nextch()
	}

	if kind == IntLit && prefix == '0' && ok && invalid >= 0 {
		s.errorf("invalid digit %q in octal literal", s.segment()[invalid])
		ok = false
	}
	if digsep&2 != 0 && ok {
		if i := invalidSep(string(s.segment())); i >= 0 {
			s.error("'_' must separate successive digits")
			ok = false
		}
	}

	s.setLit(kind, ok)
}

func prefixName(prefix rune) string {
	switch prefix {
	case 'x':
		return "hexadecimal"
	case 'o', '0':
		return "octal"
	case 'b':
		return "binary"
	default:
		return "decimal"
	}
}

func (s *xScanner) digits(base int, invalid *int) (digsep int) {
	if base <= 10 {
		max := rune('0' + base)
		for isDecimal(s.ch) || s.ch == '_' {
			ds := 1
			if s.ch == '_' {
				ds = 2
			} else if s.ch >= max && *invalid < 0 {
				_, col := s.pos()
				*invalid = int(col - s.col)
			}
			digsep |= ds
			s.nextch()
		}
	} else {
		for isHex(s.ch) || s.ch == '_' {
			ds := 1
			if s.ch == '_' {
				ds = 2
			}
			digsep |= ds
			s.nextch()
		}
	}
	return
}

func (s *xScanner) lineComment() {
	s.stop()
	s.start()
	for s.ch >= 0 && s.ch != '\n' {
		s.nextch()
	}
	if s.dirh == nil {
		return
	}
	raw := string(s.segment())
	trimmed := strings.TrimSpace(raw)
	if strings.HasPrefix(trimmed, "go:") && !strings.HasPrefix(trimmed, "go:linkname") {
		s.dirh(s.line, s.col+2, trimmed, s.blank)
	}
}

func (s *xScanner) fullComment() {
	for s.ch >= 0 {
		for s.ch == '*' {
			s.nextch()
			if s.ch == '/' {
				s.nextch()
				return
			}
		}
		s.nextch()
	}
	s.error("comment not terminated")
}

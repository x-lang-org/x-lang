// Copyright 2026 The X Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

package main

import (
	"bytes"
	"fmt"
	"go/token"
	"internal/coverage"
	"io"
	"log"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"unicode"
	"unicode/utf8"

	"cmd/internal/edit"
)

type xTokKind int

const (
	xtokEOF xTokKind = iota
	xtokIdent
	xtokString
	xtokChar
	xtokNumber
	xtokSemi
	xtokLbrace
	xtokRbrace
	xtokLparen
	xtokRparen
	xtokDot
	xtokColonColon
	xtokArrow
	xtokOther
)

type xTok struct {
	kind  xTokKind
	lit   string
	start int
	end   int
	line  int
	col   int
}

type xLineIndex struct {
	lineStarts []int
}

func newXLineIndex(src []byte) *xLineIndex {
	starts := []int{0}
	for i, b := range src {
		if b == '\n' {
			starts = append(starts, i+1)
		}
	}
	return &xLineIndex{lineStarts: starts}
}

func (li *xLineIndex) pos(off int) (line, col int) {
	// Binary search lineStarts
	lo, hi := 0, len(li.lineStarts)-1
	for lo <= hi {
		mid := (lo + hi) / 2
		if li.lineStarts[mid] <= off {
			lo = mid + 1
		} else {
			hi = mid - 1
		}
	}
	idx := lo - 1
	if idx < 0 {
		idx = 0
	}
	return idx + 1, off - li.lineStarts[idx] + 1
}

func scanXTokens(src []byte) ([]xTok, *xLineIndex) {
	li := newXLineIndex(src)
	var toks []xTok
	n := len(src)
	i := 0
	add := func(kind xTokKind, start, end int, lit string) {
		l, c := li.pos(start)
		toks = append(toks, xTok{kind: kind, lit: lit, start: start, end: end, line: l, col: c})
	}
	for i < n {
		b := src[i]
		if b == ' ' || b == '\t' || b == '\r' || b == '\n' {
			i++
			continue
		}
		if b == '/' && i+1 < n && src[i+1] == '/' {
			i += 2
			for i < n && src[i] != '\n' {
				i++
			}
			continue
		}
		if b == '/' && i+1 < n && src[i+1] == '*' {
			i += 2
			for i+1 < n && !(src[i] == '*' && src[i+1] == '/') {
				i++
			}
			if i+1 < n {
				i += 2
			} else {
				i = n
			}
			continue
		}
		if b == '"' {
			start := i
			i++
			for i < n {
				if src[i] == '\\' && i+1 < n {
					i += 2
					continue
				}
				if src[i] == '"' {
					i++
					break
				}
				i++
			}
			add(xtokString, start, i, string(src[start:i]))
			continue
		}
		if b == '`' {
			start := i
			i++
			for i < n && src[i] != '`' {
				i++
			}
			if i < n {
				i++
			}
			add(xtokString, start, i, string(src[start:i]))
			continue
		}
		if b == '\'' {
			start := i
			i++
			for i < n {
				if src[i] == '\\' && i+1 < n {
					i += 2
					continue
				}
				if src[i] == '\'' {
					i++
					break
				}
				i++
			}
			add(xtokChar, start, i, string(src[start:i]))
			continue
		}
		if b == ';' {
			add(xtokSemi, i, i+1, ";")
			i++
			continue
		}
		if b == '{' {
			add(xtokLbrace, i, i+1, "{")
			i++
			continue
		}
		if b == '}' {
			add(xtokRbrace, i, i+1, "}")
			i++
			continue
		}
		if b == '(' {
			add(xtokLparen, i, i+1, "(")
			i++
			continue
		}
		if b == ')' {
			add(xtokRparen, i, i+1, ")")
			i++
			continue
		}
		if b == '.' {
			add(xtokDot, i, i+1, ".")
			i++
			continue
		}
		if b == ':' && i+1 < n && src[i+1] == ':' {
			add(xtokColonColon, i, i+2, "::")
			i += 2
			continue
		}
		if b == '-' && i+1 < n && src[i+1] == '>' {
			add(xtokArrow, i, i+2, "->")
			i += 2
			continue
		}
		r, w := utf8.DecodeRune(src[i:])
		if r == '_' || unicode.IsLetter(r) {
			start := i
			i += w
			for i < n {
				r2, w2 := utf8.DecodeRune(src[i:])
				if r2 == '_' || unicode.IsLetter(r2) || unicode.IsDigit(r2) {
					i += w2
				} else {
					break
				}
			}
			add(xtokIdent, start, i, string(src[start:i]))
			continue
		}
		if r >= '0' && r <= '9' {
			start := i
			i++
			for i < n && (src[i] == '_' || (src[i] >= '0' && src[i] <= '9') || (src[i] >= 'a' && src[i] <= 'z') || (src[i] >= 'A' && src[i] <= 'Z') || src[i] == '.') {
				i++
			}
			add(xtokNumber, start, i, string(src[start:i]))
			continue
		}
		add(xtokOther, i, i+w, string(src[i:i+w]))
		i += w
	}
	return toks, li
}

func xCounterStmtText(counter string) string {
	switch *mode {
	case "set":
		return fmt.Sprintf("%s = 1", counter)
	case "count":
		return fmt.Sprintf("%s += 1", counter)
	case "atomic":
		prefix := ""
		if !atomicOnAtomic() {
			prefix = atomicPackageName + "::"
		}
		return fmt.Sprintf("%sadd_uint32(&%s, 1)", prefix, counter)
	default:
		return fmt.Sprintf("%s = 1", counter)
	}
}

func xHookWriteText(cv string, which int, val string) string {
	if *mode == "atomic" {
		prefix := ""
		if !atomicOnAtomic() {
			prefix = atomicPackageName + "::"
		}
		return fmt.Sprintf("%sstore_uint32(&%s[%d], %s)", prefix, cv, which, val)
	}
	return fmt.Sprintf("%s[%d] = %s", cv, which, val)
}

func (p *Package) annotateXFile(name string, content []byte, fd io.Writer) {
	toks, _ := scanXTokens(content)
	ed := edit.NewBuffer(content)

	// Find `module <seg1>(.<segN>)*` end offset
	moduleEndOff := -1
	for i := 0; i < len(toks); i++ {
		if toks[i].kind == xtokIdent && toks[i].lit == "module" {
			j := i + 1
			for j < len(toks) {
				if toks[j].kind == xtokIdent {
					moduleEndOff = toks[j].end
					if j+1 < len(toks) && toks[j+1].kind == xtokDot {
						j += 2
						continue
					}
				}
				break
			}
			break
		}
	}

	if moduleEndOff >= 0 {
		var extraImports bytes.Buffer
		if *mode == "atomic" && pkgconfig.PkgPath != "sync/atomic" {
			fmt.Fprintf(&extraImports, "\nimport sync.atomic as %s", atomicPackageName)
		}
		if pkgconfig.PkgName == "main" {
			extraImports.WriteString("\nimport runtime.coverage as _")
		}
		if extraImports.Len() > 0 {
			ed.Insert(moduleEndOff, extraImports.String())
		}
	}

	type xBlock struct {
		stLine, stCol int
		enLine, enCol int
	}
	var standaloneBlocks []xBlock

	// Walk top-level tokens tracking brace depth and locating top-level functions.
	braceDepth := 0
	for i := 0; i < len(toks); i++ {
		t := toks[i]
		if t.kind == xtokLbrace {
			braceDepth++
			continue
		}
		if t.kind == xtokRbrace {
			if braceDepth > 0 {
				braceDepth--
			}
			continue
		}
		if braceDepth != 0 {
			continue
		}
		if t.kind != xtokIdent || t.lit != "function" {
			continue
		}
		// Skip `extern function ...` or function literals / types inside expressions
		if i > 0 && toks[i-1].kind == xtokIdent && toks[i-1].lit == "extern" {
			continue
		}
		if i > 0 && !(toks[i-1].kind == xtokIdent && toks[i-1].lit == "export") && i > 1 {
			// Only top-level `function ...` or `export function ...`
			if toks[i-1].kind == xtokOther || toks[i-1].kind == xtokLparen || toks[i-1].kind == xtokColonColon {
				continue
			}
		}

		// Determine function name and locate its body `{ ... }`.
		j := i + 1
		if j >= len(toks) {
			continue
		}
		fname := "func"
		if toks[j].kind == xtokLparen {
			// Method receiver `( ... ).name`
			pdepth := 1
			j++
			for j < len(toks) && pdepth > 0 {
				if toks[j].kind == xtokLparen {
					pdepth++
				} else if toks[j].kind == xtokRparen {
					pdepth--
				}
				j++
			}
			if j+1 < len(toks) && toks[j].kind == xtokDot && toks[j+1].kind == xtokIdent {
				fname = toks[j+1].lit
				j += 2
			}
		} else if toks[j].kind == xtokIdent {
			fname = toks[j].lit
			j++
		}

		// Scan signature until function body's opening `{` at parenDepth == 0 and bracketDepth == 0.
		// Skip any `struct { ... }`, `interface { ... }`, or map return type `-> { ... }` inside signature.
		pdepth := 0
		bdepth := 0
		bodyLbraceIdx := -1
		for j < len(toks) {
			if toks[j].kind == xtokLparen {
				pdepth++
			} else if toks[j].kind == xtokRparen {
				if pdepth > 0 {
					pdepth--
				}
			} else if toks[j].kind == xtokOther && toks[j].lit == "[" {
				bdepth++
			} else if toks[j].kind == xtokOther && toks[j].lit == "]" {
				if bdepth > 0 {
					bdepth--
				}
			} else if pdepth == 0 && bdepth == 0 && toks[j].kind == xtokLbrace {
				isTypeBrace := false
				if j > 0 {
					prev := toks[j-1]
					if (prev.kind == xtokIdent && (prev.lit == "struct" || prev.lit == "interface")) || prev.kind == xtokArrow {
						isTypeBrace = true
					}
				}
				if isTypeBrace {
					// Skip type block `{ ... }`
					bd := 1
					j++
					for j < len(toks) && bd > 0 {
						if toks[j].kind == xtokLbrace {
							bd++
						} else if toks[j].kind == xtokRbrace {
							bd--
						}
						j++
					}
					continue
				}
				bodyLbraceIdx = j
				break
			}
			j++
		}
		if bodyLbraceIdx < 0 {
			continue
		}

		// Find matching closing `}` of function body.
		bd := 1
		k := bodyLbraceIdx + 1
		for k < len(toks) && bd > 0 {
			if toks[k].kind == xtokLbrace {
				bd++
			} else if toks[k].kind == xtokRbrace {
				bd--
				if bd == 0 {
					break
				}
			}
			k++
		}
		if k >= len(toks) || toks[k].kind != xtokRbrace {
			break
		}
		bodyRbraceIdx := k
		// Advance outer loop past function body.
		i = bodyRbraceIdx

		// Instrument function entry block.
		if counterStmt != nil {
			fnTok := t
			lbrace := toks[bodyLbraceIdx]
			rbrace := toks[bodyRbraceIdx]
			stPos := token.Position{Line: lbrace.line, Column: lbrace.col}
			enPos := token.Position{Line: rbrace.line, Column: rbrace.col}
			stPos, enPos = dedup(stPos, enPos)

			if *pkgcfg != "" && p != nil && p.mdb != nil {
				cv := mkCounterVarName(len(p.counterLengths))
				slot := coverage.FirstCtrOffset
				units := []coverage.CoverableUnit{{
					StLine:  uint32(stPos.Line),
					StCol:   uint32(stPos.Column),
					EnLine:  uint32(enPos.Line),
					EnCol:   uint32(enPos.Column),
					NxStmts: 1,
				}}
				p.counterLengths = append(p.counterLengths, len(units)+coverage.FirstCtrOffset)

				ppath := pkgconfig.PkgPath
				filename := ppath + "/" + filepath.Base(name)
				if pkgconfig.Local {
					filename = name
				}
				funcId := p.mdb.AddFunc(coverage.FuncDesc{
					Funcname: fname,
					Srcfile:  filename,
					Units:    units,
					Lit:      false,
				})
				regHook := xHookWriteText(cv, 0, strconv.Itoa(len(units))) + " ; " +
					xHookWriteText(cv, 1, mkPackageIdExpression()) + " ; " +
					xHookWriteText(cv, 2, strconv.Itoa(int(funcId)))
				ctrStmt := xCounterStmtText(fmt.Sprintf("%s[%d]", cv, slot))
				ed.Insert(lbrace.end, " "+regHook+" ; "+ctrStmt+" ; ")
			} else {
				_ = fnTok
				ctrIdx := len(standaloneBlocks)
				standaloneBlocks = append(standaloneBlocks, xBlock{
					stLine: stPos.Line, stCol: stPos.Column,
					enLine: enPos.Line, enCol: enPos.Column,
				})
				ctrStmt := xCounterStmtText(fmt.Sprintf("%s.count[%d]", *varVar, ctrIdx))
				ed.Insert(lbrace.end, " "+ctrStmt+" ; ")
			}
		}
	}

	newContent := ed.Bytes()
	if strings.ContainsAny(name, "\r\n") {
		panic(fmt.Sprintf("annotateXFile: name contains unexpected newline character: %q", name))
	}
	fmt.Fprintf(fd, "//line %s:1:1\n", name)
	fd.Write(newContent)

	if *pkgcfg == "" {
		// Emit standalone X counter struct
		fmt.Fprintf(fd, "\nlet mutable %s = struct {\n", *varVar)
		fmt.Fprintf(fd, "\tcount: [uint32; %d],\n", len(standaloneBlocks))
		fmt.Fprintf(fd, "\tpos: [uint32; %d],\n", 3*len(standaloneBlocks))
		fmt.Fprintf(fd, "\tnum_stmt: [uint16; %d],\n", len(standaloneBlocks))
		fmt.Fprintf(fd, "} {\n")
		fmt.Fprintf(fd, "\tpos: ([uint32; %d]) {\n", 3*len(standaloneBlocks))
		for i, blk := range standaloneBlocks {
			fmt.Fprintf(fd, "\t\t%d, %d, %#x, // [%d]\n", blk.stLine, blk.enLine, (blk.enCol&0xFFFF)<<16|(blk.stCol&0xFFFF), i)
		}
		fmt.Fprintf(fd, "\t},\n")
		fmt.Fprintf(fd, "\tnum_stmt: ([uint16; %d]) {\n", len(standaloneBlocks))
		for i := range standaloneBlocks {
			fmt.Fprintf(fd, "\t\t1, // %d\n", i)
		}
		fmt.Fprintf(fd, "\t},\n}\n")
	}

	if *mode == "atomic" {
		prefix := ""
		if !atomicOnAtomic() {
			prefix = atomicPackageName + "::"
		}
		fmt.Fprintf(fd, "\nlet _ = %sload_uint32\n", prefix)
	}

	// Suppress unused import warning on os if unused
	_ = log.Flags
	_ = os.O_RDONLY
}

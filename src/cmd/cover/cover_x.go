// Copyright 2026 The X Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

package main

import (
	"bytes"
	"fmt"
	"x/token"
	"internal/coverage"
	"io"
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
			// In X syntax an apostrophe also introduces a label
			// ('label: and break 'label). Distinguish labels from
			// rune literals by checking whether an identifier after
			// the apostrophe is immediately closed by a quote.
			r2, w2 := utf8.decode_rune(src[i+1:])
			if i+1 < n && (r2 == '_' || unicode.is_letter(r2)) {
				j := i + 1 + w2
				for j < n {
					rj, wj := utf8.decode_rune(src[j:])
					if rj == '_' || unicode.is_letter(rj) || unicode.is_digit(rj) {
						j += wj
					} else {
						break
					}
				}
				if j >= n || src[j] != '\'' {
					add(xtokOther, i, i+1, "'")
					i++
					continue
				}
			}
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
		r, w := utf8.decode_rune(src[i:])
		if r == '_' || unicode.is_letter(r) {
			start := i
			i += w
			for i < n {
				r2, w2 := utf8.decode_rune(src[i:])
				if r2 == '_' || unicode.is_letter(r2) || unicode.is_digit(r2) {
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

func find_x_funcs(name string) ([]*FuncExtent, string) {
	content, err := os.read_file(name)
	if err != nil {
		return nil, fmt.sprintf("%v", err)
	}
	toks, _ := scanXTokens([]byte(content))
	var funcs []*FuncExtent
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
		if i > 0 && toks[i-1].kind == xtokIdent && toks[i-1].lit == "extern" {
			continue
		}
		if i > 0 && !(toks[i-1].kind == xtokIdent && toks[i-1].lit == "export") && i > 1 {
			if toks[i-1].kind == xtokOther || toks[i-1].kind == xtokLparen || toks[i-1].kind == xtokColonColon {
				continue
			}
		}
		j := i + 1
		if j >= len(toks) {
			continue
		}
		fname := "func"
		if toks[j].kind == xtokLparen {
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
		pdepth := 0
		bdepth := 0
		gdepth := 0
		bodyLbraceIdx := -1
		for j < len(toks) {
			if toks[j].kind == xtokOther && toks[j].lit == "<" {
				gdepth++
				j++
				continue
			} else if toks[j].kind == xtokOther && toks[j].lit == ">" {
				if gdepth > 0 {
					gdepth--
				}
				j++
				continue
			}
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
			} else if pdepth == 0 && bdepth == 0 && gdepth == 0 && toks[j].kind == xtokLbrace {
				isTypeBrace := false
				if j > 0 {
					prev := toks[j-1]
					if (prev.kind == xtokIdent && (prev.lit == "struct" || prev.lit == "interface")) || prev.kind == xtokArrow {
						isTypeBrace = true
					}
				}
				if isTypeBrace {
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
		i = k
		lbrace := toks[bodyLbraceIdx]
		rbrace := toks[k]
		funcs = append(funcs, &FuncExtent{
			name:       fname,
			start_line: lbrace.line,
			start_col:  lbrace.col,
			end_line:   rbrace.line,
			end_col:    rbrace.col,
		})
	}
	return funcs, ""
}

func xCounterStmtText(counter string) string {
	switch *mode {
	case "set":
		return fmt.sprintf("%s = 1", counter)
	case "count":
		return fmt.sprintf("%s += 1", counter)
	case "atomic":
		prefix := ""
		if !atomic_on_atomic() {
			prefix = ATOMIC_PACKAGE_NAME + "::"
		}
		return fmt.sprintf("%sadd_uint32(&%s, 1)", prefix, counter)
	default:
		return fmt.sprintf("%s = 1", counter)
	}
}

func xHookWriteText(cv string, which int, val string) string {
	if *mode == "atomic" {
		prefix := ""
		if !atomic_on_atomic() {
			prefix = ATOMIC_PACKAGE_NAME + "::"
		}
		return fmt.sprintf("%sstore_uint32(&%s[%d], %s)", prefix, cv, which, val)
	}
	return fmt.sprintf("%s[%d] = %s", cv, which, val)
}

func (p *Package) annotate_x_file(name string, content []byte, fd io.Writer) {
	toks, _ := scanXTokens(content)
	ed := edit.new_buffer(content)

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
		if *mode == "atomic" && pkgconfig.pkg_path != "sync/atomic" {
			fmt.fprintf(&extraImports, "\nimport sync.atomic as %s", ATOMIC_PACKAGE_NAME)
		}
		if pkgconfig.pkg_name == "main" {
			extraImports.write_string("\nimport runtime.coverage as _")
		}
		if extraImports.len() > 0 {
			ed.insert(moduleEndOff, extraImports.string())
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
		gdepth := 0
		bodyLbraceIdx := -1
		for j < len(toks) {
			if toks[j].kind == xtokOther && toks[j].lit == "<" {
				gdepth++
				j++
				continue
			} else if toks[j].kind == xtokOther && toks[j].lit == ">" {
				if gdepth > 0 {
					gdepth--
				}
				j++
				continue
			}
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
			} else if pdepth == 0 && bdepth == 0 && gdepth == 0 && toks[j].kind == xtokLbrace {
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
		if counter_stmt != nil {
			fnTok := t
			lbrace := toks[bodyLbraceIdx]
			rbrace := toks[bodyRbraceIdx]
			stPos := token.Position{line: lbrace.line, column: lbrace.col}
			enPos := token.Position{line: rbrace.line, column: rbrace.col}
			stPos, enPos = dedup(stPos, enPos)

			// Find standalone block statements directly inside the function body.
			type xInnerBlock struct {
				lbraceIdx, rbraceIdx int
				stPos, enPos         token.Position
			}
			var innerBlocks []xInnerBlock
			bi := bodyLbraceIdx + 1
			for bi < bodyRbraceIdx {
				if toks[bi].kind != xtokLbrace {
					bi++
					continue
				}
				bj := bi + 1
				bd2 := 1
				for bj < bodyRbraceIdx && bd2 > 0 {
					if toks[bj].kind == xtokLbrace {
						bd2++
					} else if toks[bj].kind == xtokRbrace {
						bd2--
						if bd2 == 0 {
							break
						}
					}
					bj++
				}
				if bj >= bodyRbraceIdx || toks[bj].kind != xtokRbrace {
					break
				}
				prevLine := -1
				if bi > 0 {
					prevLine = toks[bi-1].line
				}
				if toks[bi].line != prevLine {
					bsPos := token.Position{line: toks[bi].line, column: toks[bi].col}
					bePos := token.Position{line: toks[bj].line, column: toks[bj].col}
					bsPos, bePos = dedup(bsPos, bePos)
					innerBlocks = append(innerBlocks, xInnerBlock{lbraceIdx: bi, rbraceIdx: bj, stPos: bsPos, enPos: bePos})
				}
				bi = bj + 1
			}

			if *pkgcfg != "" && p != nil && p.mdb != nil {
				cv := mk_counter_var_name(len(p.counter_lengths))
				slot := coverage.FIRST_CTR_OFFSET
				units := []coverage.CoverableUnit{{
					st_line:  uint32(stPos.line),
					st_col:   uint32(stPos.column),
					en_line:  uint32(enPos.line),
					en_col:   uint32(enPos.column),
					nx_stmts: 1,
				}}
				for _, ib := range innerBlocks {
					units = append(units, coverage.CoverableUnit{
						st_line:  uint32(ib.stPos.line),
						st_col:   uint32(ib.stPos.column),
						en_line:  uint32(ib.enPos.line),
						en_col:   uint32(ib.enPos.column),
						nx_stmts: 1,
					})
				}
				p.counter_lengths = append(p.counter_lengths, len(units)+coverage.FIRST_CTR_OFFSET)

				ppath := pkgconfig.pkg_path
				filename := ppath + "/" + filepath.base(name)
				if pkgconfig.local {
					filename = name
				}
				funcId := p.mdb.add_func(coverage.FuncDesc{
					funcname: fname,
					srcfile:  filename,
					units:    units,
					lit:      false,
				})
				regHook := xHookWriteText(cv, 0, strconv.itoa(len(units))) + " ; " +
					xHookWriteText(cv, 1, mk_package_id_expression()) + " ; " +
					xHookWriteText(cv, 2, strconv.itoa(int(funcId)))
				ctrStmt := xCounterStmtText(fmt.sprintf("%s[%d]", cv, slot))
				ed.insert(lbrace.end, " "+regHook+" ; "+ctrStmt+" ; ")
				for i, ib := range innerBlocks {
					bctr := xCounterStmtText(fmt.sprintf("%s[%d]", cv, slot+1+i))
					ed.insert(toks[ib.lbraceIdx].end, " "+bctr+" ; ")
				}
			} else {
				_ = fnTok
				ctrIdx := len(standaloneBlocks)
				standaloneBlocks = append(standaloneBlocks, xBlock{
					stLine: stPos.line, stCol: stPos.column,
					enLine: enPos.line, enCol: enPos.column,
				})
				ctrStmt := xCounterStmtText(fmt.sprintf("%s.count[%d]", *var_var, ctrIdx))
				ed.insert(lbrace.end, " "+ctrStmt+" ; ")
				for _, ib := range innerBlocks {
					bIdx := len(standaloneBlocks)
					standaloneBlocks = append(standaloneBlocks, xBlock{
						stLine: ib.stPos.line, stCol: ib.stPos.column,
						enLine: ib.enPos.line, enCol: ib.enPos.column,
					})
					bctr := xCounterStmtText(fmt.sprintf("%s.count[%d]", *var_var, bIdx))
					ed.insert(toks[ib.lbraceIdx].end, " "+bctr+" ; ")
				}
			}
		}
	}

	newContent := ed.bytes()
	if strings.contains_any(name, "\r\n") {
		panic(fmt.sprintf("annotate_x_file: name contains unexpected newline character: %q", name))
	}
	fmt.fprintf(fd, "//line %s:1:1\n", name)
	fd.write(newContent)

	if *pkgcfg == "" {
		// Emit standalone X counter struct
		fmt.fprintf(fd, "\nlet mutable %s = struct {\n", *var_var)
		fmt.fprintf(fd, "\tcount: [uint32; %d],\n", len(standaloneBlocks))
		fmt.fprintf(fd, "\tpos: [uint32; %d],\n", 3*len(standaloneBlocks))
		fmt.fprintf(fd, "\tnum_stmt: [uint16; %d],\n", len(standaloneBlocks))
		fmt.fprintf(fd, "} {\n")
		fmt.fprintf(fd, "\tpos: ([uint32; %d]) {\n", 3*len(standaloneBlocks))
		for i, blk := range standaloneBlocks {
			fmt.fprintf(fd, "\t\t%d, %d, %#x, // [%d]\n", blk.stLine, blk.enLine, (blk.enCol&0xFFFF)<<16|(blk.stCol&0xFFFF), i)
		}
		fmt.fprintf(fd, "\t},\n")
		fmt.fprintf(fd, "\tnum_stmt: ([uint16; %d]) {\n", len(standaloneBlocks))
		for i := range standaloneBlocks {
			fmt.fprintf(fd, "\t\t1, // %d\n", i)
		}
		fmt.fprintf(fd, "\t},\n}\n")
	}

	if *mode == "atomic" {
		prefix := ""
		if !atomic_on_atomic() {
			prefix = ATOMIC_PACKAGE_NAME + "::"
		}
		fmt.fprintf(fd, "\nlet _ = %sload_uint32\n", prefix)
	}

}

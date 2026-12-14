// Copyright 2026 The X Language Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

package syntax

import "internal/buildcfg"

var xUnixOS = map[string]bool{
	"aix":       true,
	"android":   true,
	"darwin":    true,
	"dragonfly": true,
	"freebsd":   true,
	"hurd":      true,
	"illumos":   true,
	"ios":       true,
	"linux":     true,
	"netbsd":    true,
	"openbsd":   true,
	"solaris":   true,
}

func evalXTargetTag(tag string) bool {
	goos := buildcfg.GOOS
	goarch := buildcfg.GOARCH
	switch tag {
	case "gc":
		return true
	case "gccgo", "cgo", "faketime", "boringcrypto", "race", "msan", "asan",
		"netgo", "osusergo", "math_big_pure_go", "quicbasicnet":
		return false
	case "unix":
		return xUnixOS[goos]
	case "android", "darwin", "ios", "linux", "windows", "freebsd", "openbsd", "netbsd",
		"dragonfly", "solaris", "illumos", "aix", "plan9", "js", "wasip1", "hurd", "zos", "tamago":
		return goos == tag
	case "386", "amd64", "amd64p32", "arm", "armbe", "arm64", "arm64be",
		"loong64", "mips", "mipsle", "mips64", "mips64le", "ppc", "ppc64", "ppc64le",
		"riscv", "riscv64", "s390", "s390x", "sparc", "sparc64", "wasm":
		return goarch == tag
	default:
		return false
	}
}

// parseAndEvalTargetAttr parses the interior of `@target( ... )` after `(` is consumed,
// stopping right after consuming the matching `)`.
func (p *xParser) parseAndEvalTargetAttr() bool {
	res := p.parseTargetOr()
	p.want(xtRparen)
	return res
}

func (p *xParser) parseTargetOr() bool {
	lhs := p.parseTargetAnd()
	for p.tok == xtOrKw {
		p.next()
		rhs := p.parseTargetAnd()
		lhs = lhs || rhs
	}
	return lhs
}

func (p *xParser) parseTargetAnd() bool {
	lhs := p.parseTargetUnary()
	for p.tok == xtAndKw {
		p.next()
		rhs := p.parseTargetUnary()
		lhs = lhs && rhs
	}
	return lhs
}

func (p *xParser) parseTargetUnary() bool {
	if p.tok == xtNotKw || (p.tok == xtOp && p.op == Not) {
		p.next()
		return !p.parseTargetUnary()
	}
	return p.parseTargetPrimary()
}

func (p *xParser) parseTargetPrimary() bool {
	if p.tok == xtLparen {
		p.next()
		v := p.parseTargetOr()
		p.want(xtRparen)
		return v
	}

	if p.tok == xtName {
		key := p.lit
		p.next()
		if p.tok == xtIs {
			p.next()
			var val string
			if p.tok == xtName || p.tok == xtLit {
				val = p.lit
				p.next()
			} else {
				p.syntaxError("expected identifier in @target")
				return false
			}
			switch key {
			case "platform":
				if val == "unix" {
					return xUnixOS[buildcfg.GOOS]
				}
				return buildcfg.GOOS == val
			case "architecture":
				return buildcfg.GOARCH == val
			default:
				return evalXTargetTag(val)
			}
		}
		return evalXTargetTag(key)
	}

	if p.tok == xtLit && p.kind == IntLit {
		val := p.lit
		p.next()
		return evalXTargetTag(val)
	}

	p.syntaxError("unexpected token in @target: " + p.tok.String())
	p.next()
	return false
}

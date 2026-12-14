package main

import (
	"go/types"
	"regexp"
	"strings"
	"unicode"
)

var (
	reDocRefDef  = regexp.MustCompile(`^\s*\[([^\]]+)\]:\s+\S+`)
	reDocLink    = regexp.MustCompile(`\[(\*?)([A-Za-z_][A-Za-z0-9_]*)(?:\.([A-Za-z_][A-Za-z0-9_]*))?\]`)
	reDocURL     = regexp.MustCompile(`https?://\S+`)
	reDocLen     = regexp.MustCompile(`\blen\(([A-Za-z_][A-Za-z0-9_.]*)\)`)
	reDocCap     = regexp.MustCompile(`\bcap\(([A-Za-z_][A-Za-z0-9_.]*)\)`)
	reDocByteSlc = regexp.MustCompile(`\[\]byte\b`)
	reDocRunes   = regexp.MustCompile(`\brunes\b`)
	reDocRune    = regexp.MustCompile(`\brune\b`)
	reDocGoros   = regexp.MustCompile(`\bgoroutines\b`)
	reDocGoro    = regexp.MustCompile(`\bgoroutine\b`)
)

func (c *lowerCtx) cleanDocLines(lines []string, goDeclName, xDeclName string) []string {
	if len(lines) == 0 {
		return nil
	}

	refLinks := make(map[string]bool)
	for _, ln := range lines {
		if m := reDocRefDef.FindStringSubmatch(ln); m != nil {
			refLinks[strings.ToLower(m[1])] = true
		}
	}

	out := make([]string, len(lines))
	copy(out, lines)

	// Replace leading Go symbol name on the first non-empty doc line (e.g. "EOF is..." -> "eof is...")
	if goDeclName != "" && xDeclName != "" && goDeclName != xDeclName {
		for i, ln := range out {
			trimmed := strings.TrimSpace(ln)
			if trimmed == "" {
				continue
			}
			if strings.HasPrefix(ln, goDeclName+" ") {
				out[i] = xDeclName + ln[len(goDeclName):]
			} else if ln == goDeclName {
				out[i] = xDeclName
			}
			break
		}
	}

	for i, ln := range out {
		if reDocRefDef.MatchString(ln) {
			continue
		}
		out[i] = c.cleanDocLineSegments(ln, refLinks)
	}
	return out
}

func (c *lowerCtx) cleanDocLineSegments(line string, refLinks map[string]bool) string {
	urlLocs := reDocURL.FindAllStringIndex(line, -1)
	if len(urlLocs) == 0 {
		return c.transformDocSegment(line, refLinks)
	}
	var sb strings.Builder
	prev := 0
	for _, loc := range urlLocs {
		if loc[0] > prev {
			sb.WriteString(c.transformDocSegment(line[prev:loc[0]], refLinks))
		}
		sb.WriteString(line[loc[0]:loc[1]])
		prev = loc[1]
	}
	if prev < len(line) {
		sb.WriteString(c.transformDocSegment(line[prev:], refLinks))
	}
	return sb.String()
}

func (c *lowerCtx) transformDocSegment(seg string, refLinks map[string]bool) string {
	// 1. Convert Go doc symbol links [Sym], [*Type], [Pkg.Sym], [Type.Method]
	matches := reDocLink.FindAllStringSubmatchIndex(seg, -1)
	if len(matches) > 0 {
		var sb strings.Builder
		prev := 0
		for _, loc := range matches {
			sb.WriteString(seg[prev:loc[0]])
			fullMatch := seg[loc[0]:loc[1]]
			afterIdx := loc[1]

			replaced := fullMatch
			// Skip markdown inline links `[foo](url)` or ref defs `[foo]:` or double-brackets
			nextIsParenOrColon := afterIdx < len(seg) && (seg[afterIdx] == '(' || seg[afterIdx] == ':')
			inner := fullMatch[1 : len(fullMatch)-1]
			isRef := refLinks[strings.ToLower(inner)]
			if !nextIsParenOrColon && !isRef {
				star := seg[loc[2]:loc[3]]
				partA := seg[loc[4]:loc[5]]
				partB := ""
				if loc[6] >= 0 {
					partB = seg[loc[6]:loc[7]]
				}
				if conv, ok := c.convertDocSym(star != "", partA, partB); ok {
					replaced = conv
				}
			}
			sb.WriteString(replaced)
			prev = loc[1]
		}
		sb.WriteString(seg[prev:])
		seg = sb.String()
	}

	// 2. Convert common Go idioms in prose
	seg = reDocLen.ReplaceAllString(seg, "$1.length()")
	seg = reDocCap.ReplaceAllString(seg, "$1.capacity()")
	seg = reDocByteSlc.ReplaceAllString(seg, "[byte]")
	seg = reDocRunes.ReplaceAllString(seg, "characters")
	seg = reDocRune.ReplaceAllString(seg, "character")
	seg = reDocGoros.ReplaceAllString(seg, "tasks")
	seg = reDocGoro.ReplaceAllString(seg, "task")
	return seg
}

func (c *lowerCtx) convertDocSym(isPtr bool, partA, partB string) (string, bool) {
	ptrPrefix := ""
	if isPtr {
		ptrPrefix = "&"
	}

	if partB != "" {
		// Check imported packages by package name or alias
		if c.lpkg != nil && c.lpkg.Pkg != nil {
			for _, imp := range c.lpkg.Pkg.Imports() {
				alias := c.pkgAliases[imp.Path()]
				if imp.Name() == partA || alias == partA || DefaultPkgAlias(imp.Path()) == partA {
					if alias == "" {
						alias = DefaultPkgAlias(imp.Path())
					}
					var symX string
					if obj := imp.Scope().Lookup(partB); obj != nil {
						symX = c.qualifiedSymbolXName(obj, partB)
					} else {
						symX = docFallbackQualSym(partB)
					}
					return "`" + ptrPrefix + alias + "::" + symX + "`", true
				}
			}
			if c.lpkg.Pkg.Scope() != nil {
				if obj := c.lpkg.Pkg.Scope().Lookup(partA); obj != nil {
					if _, isType := obj.(*types.TypeName); isType {
						return "`" + ptrPrefix + SafeTypeName(partA) + "." + SafeMemberName(partB) + "`", true
					}
				}
			}
		}
		if len(partA) > 0 && unicode.IsUpper(rune(partA[0])) {
			return "`" + ptrPrefix + SafeTypeName(partA) + "." + SafeMemberName(partB) + "`", true
		}
		return "", false
	}

	// Single identifier [partA]
	if c.lpkg != nil && c.lpkg.Pkg != nil && c.lpkg.Pkg.Scope() != nil {
		if obj := c.lpkg.Pkg.Scope().Lookup(partA); obj != nil {
			var kind string
			switch obj.(type) {
			case *types.TypeName:
				kind = "type"
			case *types.Const:
				kind = "const"
			default:
				kind = "var"
			}
			return "`" + ptrPrefix + c.declXName(obj, partA, kind) + "`", true
		}
	}
	if isPtr && len(partA) > 0 && unicode.IsUpper(rune(partA[0])) {
		return "`&" + SafeTypeName(partA) + "`", true
	}
	return "", false
}

func docFallbackQualSym(sym string) string {
	// Heuristic for uninspected constant names like EOF / MaxInt
	allUpper := len(sym) > 1
	for _, r := range sym {
		if !(unicode.IsUpper(r) || unicode.IsDigit(r) || r == '_') {
			allUpper = false
			break
		}
	}
	if allUpper {
		return SafeConstName(sym)
	}
	return SafeVarName(sym)
}

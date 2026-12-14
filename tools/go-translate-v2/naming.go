package main

import (
	"go/types"
	"strings"
	"unicode"
)

// HardKeywords are strictly reserved words in X that cannot be used as bare identifiers.
// Contextual keywords (in, is, as, where, wait, race, timeout, handle, record, operation,
// given, needs, new, use, internal, final, val, var, mut, eq, ne, together, foreign,
// external, try, catch, throw, throws, finally, null, match) are intentionally excluded
// so API names like `in`, `is`, `as`, `wait`, `new` remain natural English without `_` suffixes.
var HardKeywords = map[string]bool{
	"let":          true,
	"mutable":      true,
	"const":        true,
	"function":     true,
	"async":        true,
	"await":        true,
	"return":       true,
	"if":           true,
	"else":         true,
	"when":         true,
	"while":        true,
	"loop":         true,
	"break":        true,
	"continue":     true,
	"type":         true,
	"class":        true,
	"enum":         true,
	"module":       true,
	"import":       true,
	"export":       true,
	"defer":        true,
	"with":         true,
	"concurrently": true,
	"and":          true,
	"or":           true,
	"not":          true,
	"true":         true,
	"false":        true,
	"nil":          true,
	"any":          true,
	"for":          true,
}

// SemanticRenames maps hard-keyword collisions to natural English alternatives
// instead of appending an ugly trailing underscore.
var SemanticRenames = map[string]string{
	"or":           "or_else",
	"and":          "and_also",
	"not":          "negate",
	"type":         "type_val",
	"loop":         "loop_count",
	"return":       "ret_val",
	"export":       "export_item",
	"import":       "import_item",
	"function":     "func_val",
	"for":          "for_item",
	"if":           "if_cond",
	"else":         "else_branch",
	"true":         "true_val",
	"false":        "false_val",
	"nil":          "nil_val",
	"module":       "module_val",
	"break":        "break_val",
	"continue":     "continue_val",
	"const":        "const_val",
	"let":          "let_val",
	"class":        "class_val",
	"enum":         "enum_val",
	"defer":        "defer_val",
	"with":         "with_val",
	"async":        "async_val",
	"await":        "await_val",
	"any":          "any_val",
	"when":         "when_val",
	"while":        "while_val",
	"mutable":      "mutable_val",
	"concurrently": "concurrently_val",
	"integer":      "integer_val",
	"boolean":      "boolean_val",
	"character":    "character_val",
}

// ReservedBuiltinTypes prevents package-declared types (e.g. `net.Error`, `math/big.Float`)
// from shadowing X's built-in wrapper types (`Error`, `Float`, `String`, ...).
var ReservedBuiltinTypes = map[string]string{
	"Error":     "ErrorValue",
	"Float":     "FloatValue",
	"String":    "StringValue",
	"Integer":   "IntegerValue",
	"Boolean":   "BooleanValue",
	"Character": "CharacterValue",
	"Unit":      "UnitType",
	"Any":       "AnyType",
	"Never":     "NeverType",
	"Dynamic":   "DynamicType",
}

// GoPrimitiveTypes maps Go basic types to clean, backtick-free X type names.
var GoPrimitiveTypes = map[types.BasicKind]string{
	types.Bool:       "boolean",
	types.UntypedBool: "boolean",
	types.String:     "string",
	types.UntypedString: "string",
	types.Int:        "integer",
	types.UntypedInt: "integer",
	types.Int8:       "int8",
	types.Int16:      "int16",
	types.Int32:      "int32", // Note: Go's alias `rune` is checked via TypeName before BasicKind when possible
	types.Int64:      "int64",
	types.Uint:       "uint",
	types.Uint8:      "byte", // `byte` and `uint8` share canonical X name `byte` in Go types
	types.Uint16:     "uint16",
	types.Uint32:     "uint32",
	types.Uint64:     "uint64",
	types.Uintptr:    "uintptr",
	types.Float32:    "float32",
	types.Float64:    "float",
	types.UntypedFloat: "float",
	types.Complex64:  "complex32",
	types.Complex128: "complex64",
	types.UntypedComplex: "complex64",
	types.UntypedRune: "character",
	types.UnsafePointer: "unsafe::Pointer",
}

// ToSnake converts Go CamelCase/acronym identifiers to X snake_case.
// Preserves non-ASCII letters (e.g. Greek γ2, η) and leading underscores if only underscores.
func ToSnake(name string) string {
	if name == "" || name == "_" {
		return name
	}
	// Preserve purely underscore names
	allUnder := true
	for _, r := range name {
		if r != '_' {
			allUnder = false
			break
		}
	}
	if allUnder {
		return name
	}

	runes := []rune(name)
	var b strings.Builder
	for i, r := range runes {
		if r == '_' {
			if b.Len() > 0 && !strings.HasSuffix(b.String(), "_") {
				b.WriteRune('_')
			}
			continue
		}
		if unicode.IsUpper(r) {
			if i > 0 {
				prev := runes[i-1]
				hasNextLower := i+1 < len(runes) && unicode.IsLower(runes[i+1])
				if prev != '_' && (unicode.IsLower(prev) || unicode.IsDigit(prev) || (unicode.IsUpper(prev) && hasNextLower)) {
					if !strings.HasSuffix(b.String(), "_") {
						b.WriteRune('_')
					}
				}
			}
			b.WriteRune(unicode.ToLower(r))
		} else {
			b.WriteRune(r)
		}
	}
	out := strings.Trim(b.String(), "_")
	for strings.Contains(out, "__") {
		out = strings.ReplaceAll(out, "__", "_")
	}
	if !strings.HasPrefix(name, "_") && strings.HasSuffix(name, "_") && out != "" && !strings.HasSuffix(out, "_") {
		out += "_"
	}
	// Preserve standard math/IEEE term "nan" (e.g. isNaN -> is_nan, NaN -> nan)
	out = strings.ReplaceAll(out, "_na_n_", "_nan_")
	if strings.HasSuffix(out, "_na_n") {
		out = strings.TrimSuffix(out, "_na_n") + "_nan"
	} else if out == "na_n" {
		out = "nan"
	}
	if out == "" {
		out = strings.ToLower(name)
	}
	if len(out) > 0 && out[0] >= '0' && out[0] <= '9' {
		out = "_" + out
	}
	return out
}

// ToShoutingSnake converts a Go constant name to UPPER_SNAKE_CASE.
func ToShoutingSnake(name string) string {
	if name == "" || name == "_" {
		return name
	}
	return strings.ToUpper(ToSnake(name))
}

// ToPascal converts a Go type name to PascalCase.
func ToPascal(name string) string {
	if name == "" || name == "_" {
		return name
	}
	trimmed := strings.TrimLeft(name, "_")
	if trimmed == "" {
		return "_"
	}
	runes := []rune(trimmed)
	runes[0] = unicode.ToUpper(runes[0])
	res := string(runes)
	if renamed, ok := ReservedBuiltinTypes[res]; ok {
		return renamed
	}
	return res
}

// SafeIdent maps a snake_case identifier safely around HardKeywords.
func SafeIdent(snake string) string {
	if snake == "" || snake == "_" {
		return snake
	}
	if renamed, ok := SemanticRenames[snake]; ok {
		return renamed
	}
	if HardKeywords[snake] {
		return snake + "_val"
	}
	return snake
}

// SafeVarName converts a Go local/param/function name to X snake_case, avoiding hard keywords.
func SafeVarName(goName string) string {
	if goName == "_" {
		return "_"
	}
	return SafeIdent(ToSnake(goName))
}

// MemberAllowedKeywords are keywords valid in member/method position after `.` or `::`.
var MemberAllowedKeywords = map[string]bool{
	"type":         true,
	"any":          true,
	"loop":         true,
	"with":         true,
	"and":          true,
	"or":           true,
	"not":          true,
	"class":        true,
	"enum":         true,
	"module":       true,
	"import":       true,
	"export":       true,
	"const":        true,
	"function":     true,
	"defer":        true,
	"async":        true,
	"await":        true,
	"concurrently": true,
	"return":       true,
	"break":        true,
	"continue":     true,
	"if":           true,
	"else":         true,
	"when":         true,
	"while":        true,
	"for":          true,
	"let":          true,
	"mutable":      true,
}

// SafeMemberName converts a Go struct field or method name to X snake_case,
// allowing contextual keywords (e.g. `type`, `any`, `and`, `or`) after `.` or `::`.
func SafeMemberName(goName string) string {
	if goName == "_" || goName == "" {
		return goName
	}
	snake := ToSnake(goName)
	if MemberAllowedKeywords[snake] {
		return snake
	}
	return SafeIdent(snake)
}

// SafeConstName converts a Go constant name to UPPER_SNAKE_CASE, avoiding hard keywords.
func SafeConstName(goName string) string {
	if goName == "_" {
		return "_"
	}
	s := ToShoutingSnake(goName)
	if HardKeywords[s] {
		return s + "_VAL"
	}
	return s
}

// SafeTypeName converts a Go declared type name to PascalCase, avoiding reserved X wrapper names.
func SafeTypeName(goName string) string {
	if goName == "" || goName == "_" {
		return goName
	}
	p := ToPascal(goName)
	if HardKeywords[p] {
		return p + "Type"
	}
	return p
}

// SafeLabelName turns a Go label into a keyword-immune X label (`'name`).
func SafeLabelName(goName string) string {
	s := ToSnake(goName)
	if s == "" {
		s = "lbl"
	}
	return "'" + s
}

// ModuleName converts Go import path ("encoding/hex") to X module name ("std.encoding.hex").
func ModuleName(goPkg string) string {
	return "std." + strings.ReplaceAll(goPkg, "/", ".")
}

// sanitizeAlias converts package path fragments (e.g. "v1.0.0", "x-pkg") into valid X identifier text.
func sanitizeAlias(raw string) string {
	r := strings.ReplaceAll(raw, ".", "_")
	r = strings.ReplaceAll(r, "-", "_")
	return SafeVarName(r)
}

// DefaultPkgAlias returns the qualifier prefix used inside X code for an imported package.
// Note: if two imported packages share the last segment, PackageAliases resolves uniqueness.
func DefaultPkgAlias(goPkg string) string {
	parts := strings.Split(goPkg, "/")
	last := parts[len(parts)-1]
	// Handle v2/v3 versioned packages like math/rand/v2 -> rand_v2, or v1.0.0 -> entropy_v1_0_0
	if len(parts) >= 2 && len(last) >= 2 && last[0] == 'v' && last[1] >= '0' && last[1] <= '9' {
		last = parts[len(parts)-2] + "_" + last
	}
	return sanitizeAlias(last)
}

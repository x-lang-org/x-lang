; Comments
(line_comment) @comment
(block_comment) @comment

; General identifiers (fallback, lowest precedence)
(identifier) @variable

((identifier) @constant
  (#match? @constant "^[A-Z][A-Z0-9_]*$"))

; Literals
(string_literal) @string
(escape_sequence) @string.escape
(char_literal) @string.special
(int_literal) @number
(float_literal) @number.float
(imaginary_literal) @number.float
(boolean_literal) @boolean
(nil_literal) @constant.builtin
(label) @label

; Attributes (@target(...))
(attribute
  "@" @attribute
  name: (identifier) @attribute)

(attribute_is_expression
  ["platform" "architecture"] @keyword
  "is" @keyword.operator)

; Keywords
[
  "module"
  "import"
  "export"
  "public"
  "private"
  "struct"
  "interface"
  "extends"
  "type"
  "alias"
  "const"
  "let"
  "mutable"
  "function"
  "extern"
  "return"
  "if"
  "else"
  "when"
  "while"
  "loop"
  "for"
  "break"
  "continue"
  "label"
  "jump"
  "defer"
  "concurrently"
  "wait"
  "race"
] @keyword

[
  "and"
  "or"
  "not"
  "as"
  "is"
  "in"
] @keyword.operator

; Fields / Properties (before method calls so obj.method() wins over @property)
(struct_field
  name: (identifier) @property)

(struct_field_init
  name: (identifier) @property)

(member_expression
  member: (identifier) @property)

; Namespaces / Modules (before calls)
(module_path
  (identifier) @namespace)

(qualified_type
  package: (identifier) @namespace)

(static_path_expression
  base: (identifier) @namespace)

; Constants, Parameters & Receivers
(const_declaration
  name: (identifier) @constant)

(parameter
  name: (identifier) @variable.parameter)

(receiver
  name: (identifier) @variable.parameter)

; Function, Method & Interface Method Declarations
(function_declaration
  name: (identifier) @function)

(function_declaration
  receiver: (receiver)
  name: (identifier) @function.method)

(extern_function_declaration
  name: (identifier) @function)

(extern_function_declaration
  receiver: (receiver)
  name: (identifier) @function.method)

(interface_method
  name: (identifier) @function.method)

; Calls (after @property and @namespace)
(call_expression
  function: (identifier) @function.call)

(call_expression
  function: (static_path_expression
    member: (identifier) @function.call))

(call_expression
  function: (member_expression
    member: (identifier) @function.method.call))

(call_expression
  function: (generic_instantiation_expression
    function: (identifier) @function.call))

(call_expression
  function: (generic_instantiation_expression
    function: (static_path_expression
      member: (identifier) @function.call)))

(call_expression
  function: (generic_instantiation_expression
    function: (member_expression
      member: (identifier) @function.method.call)))

(type_method_call_expression
  method: (identifier) @function.call)

; Builtin function calls (after generic/direct calls)
((call_expression
  function: (identifier) @function.builtin)
  (#any-of? @function.builtin "panic" "recover" "min" "max" "complex" "make"))

((call_expression
  function: (generic_instantiation_expression
    function: (identifier) @function.builtin))
  (#any-of? @function.builtin "try_as" "assert_as"))

; Types, Builtin Types & Wildcard _ (most specific last)
(type_identifier) @type

((type_identifier) @type.builtin
  (#any-of? @type.builtin
    "integer" "int8" "int16" "int32" "int64"
    "uint" "uint8" "uint16" "uint32" "uint64" "uintptr"
    "byte" "float" "float32" "complex32" "complex64"
    "boolean" "string" "character" "any" "unit"
    "Error" "Comparable" "Channel"))

(when_arm
  (type_identifier) @variable.special
  (#eq? @variable.special "_"))

; Operators & Punctuation
[
  "+"
  "-"
  "*"
  "/"
  "%"
  "="
  "+="
  "-="
  "*="
  "/="
  "%="
  "&="
  "|="
  "^="
  "<<="
  ">>="
  "=="
  "!="
  "<"
  "<="
  ">"
  ">="
  "~"
  "&"
  "|"
  "^"
  "<<"
  ">>"
  ".."
  "..<"
  "..."
  "->"
  "=>"
] @operator

[
  "("
  ")"
  "{"
  "}"
  "["
  "]"
] @punctuation.bracket

[
  ","
  ";"
  ":"
  "."
  "::"
] @punctuation.delimiter

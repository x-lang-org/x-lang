(struct_declaration
  "export"? @context
  "struct" @context
  name: (type_identifier) @name) @item

(struct_field
  "export"? @context
  name: (identifier) @name) @item

(interface_declaration
  "export"? @context
  "interface" @context
  name: (type_identifier) @name) @item

(interface_method
  "function" @context
  name: (identifier) @name) @item

(type_declaration
  "export"? @context
  "type" @context
  name: (type_identifier) @name) @item

(alias_declaration
  "export"? @context
  "alias" @context
  name: (type_identifier) @name) @item

(source_file
  (const_declaration
    "export"? @context
    "const" @context
    name: (identifier) @name) @item)

(source_file
  (var_declaration
    "export"? @context
    "let" @context
    name: (identifier) @name) @item)

(function_declaration
  "export"? @context
  "function" @context
  receiver: (receiver)? @context
  name: (identifier) @name) @item

(extern_function_declaration
  "export"? @context
  "extern" @context
  "function" @context
  receiver: (receiver)? @context
  name: (identifier) @name) @item

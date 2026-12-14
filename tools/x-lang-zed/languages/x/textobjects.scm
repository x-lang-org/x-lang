(function_declaration
  body: (block) @function.inside) @function.around

(extern_function_declaration) @function.around

(lambda_expression
  body: (block) @function.inside) @function.around

(interface_method) @function.around

(struct_declaration
  "{"
  (_) @class.inside
  "}") @class.around

(interface_declaration
  "{"
  (_) @class.inside
  "}") @class.around

(line_comment) @comment.inside
(block_comment) @comment.inside
(line_comment)+ @comment.around
(block_comment) @comment.around

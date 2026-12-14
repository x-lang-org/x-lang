// Tree-sitter AST grammar for the X programming language (matched to X stdlib).

const PREC = {
  COMMENT: 1,
  LOW: 1,
  RANGE: 2,
  OR: 3,
  AND: 4,
  COMPARE: 5,
  BIT_OR: 6,
  BIT_XOR: 7,
  BIT_AND: 8,
  SHIFT: 9,
  ADD: 10,
  MUL: 11,
  CAST: 12,
  UNARY: 13,
  CALL: 14,
  COMPOSITE: 15,
};

const CONTEXTUAL_KEYWORDS = [
  'alias',
  'as',
  'is',
  'in',
  'wait',
  'label',
  'platform',
  'public',
  'private',
];

const BUILTIN_TYPE_NAMES = [
  'integer',
  'int8',
  'int16',
  'int32',
  'int64',
  'uint',
  'uint8',
  'uint16',
  'uint32',
  'uint64',
  'uintptr',
  'byte',
  'float',
  'float32',
  'complex32',
  'complex64',
  'boolean',
  'string',
  'character',
  'any',
  'unit',
  'Error',
  'Comparable',
  'Channel',
];

module.exports = grammar({
  name: 'x',

  extras: $ => [
    /[ \t\r\n]/,
    $.line_comment,
    $.block_comment,
  ],

  word: $ => $.identifier,

  conflicts: $ => [
    [$.map_literal, $.block],
    [$.parenthesized_type, $._func_type_param],
    [$.tuple_type, $._func_type_param],
    [$.type_identifier, $._ident_or_ctx],
    [$.type_identifier, $._member_name],
    [$.alias_declaration, $.contextual_keyword],
    [$.when_statement, $.map_literal],
    [$._postfix_expression, $.generic_instantiation_expression],
    [$._atom, $.generic_instantiation_expression],
    [$._simple_type, $.generic_type],
  ],

  rules: {
    source_file: $ => seq(
      optional($.module_declaration),
      repeat($._top_level_item),
    ),

    _terminator: _ => choice('\n', ';'),

    line_comment: _ => token(prec(PREC.COMMENT, seq('//', /[^\n]*/))),
    block_comment: _ => token(prec(PREC.COMMENT, seq('/*', /[^*]*\*+([^/*][^*]*\*+)*/, '/'))),

    // =========================================================================
    // Top-Level Declarations
    // =========================================================================

    module_declaration: $ => prec.right(seq(
      'module',
      field('path', $.module_path),
      optional($._terminator),
    )),

    module_path: $ => sep1(choice($._member_name, $.int_literal, $.float_literal), '.'),

    _top_level_item: $ => choice(
      $.import_declaration,
      $.struct_declaration,
      $.interface_declaration,
      $.type_declaration,
      $.alias_declaration,
      $.const_declaration,
      $.var_declaration,
      $.function_declaration,
      $.extern_function_declaration,
    ),

    import_declaration: $ => seq(
      'import',
      field('path', $.module_path),
      optional(seq('as', field('alias', $.module_path))),
      optional($._terminator),
    ),

    attribute: $ => seq(
      '@',
      field('name', $._ident_or_ctx),
      optional(seq('(', optional($._attribute_expr), ')')),
    ),

    _attribute_expr: $ => choice(
      $.attribute_binary_expression,
      $.attribute_unary_expression,
      $.attribute_is_expression,
      $.attribute_paren_expression,
      $._ident_or_ctx,
    ),

    attribute_binary_expression: $ => choice(
      prec.left(PREC.OR, seq($._attribute_expr, 'or', $._attribute_expr)),
      prec.left(PREC.AND, seq($._attribute_expr, 'and', $._attribute_expr)),
    ),

    attribute_unary_expression: $ => prec.right(PREC.UNARY, seq('not', $._attribute_expr)),

    attribute_is_expression: $ => prec.left(PREC.CAST + 1, seq(
      choice('platform', 'architecture', $._ident_or_ctx),
      'is',
      choice($._ident_or_ctx, $.int_literal),
    )),

    attribute_paren_expression: $ => seq('(', $._attribute_expr, ')'),

    struct_declaration: $ => seq(
      repeat($.attribute),
      optional('export'),
      'struct',
      field('name', $._type_name),
      optional(field('type_parameters', $.type_parameters)),
      '{',
      commaSep($.struct_field),
      '}',
    ),

    struct_field: $ => seq(
      optional(choice('export', 'public', 'private')),
      field('name', $._member_name),
      ':',
      field('type', $._type),
    ),

    interface_declaration: $ => seq(
      repeat($.attribute),
      optional('export'),
      'interface',
      field('name', $._type_name),
      optional(field('type_parameters', $.type_parameters)),
      choice(
        seq(
          optional(seq('extends', sep1($._type, ','))),
          '{',
          repeat($.interface_method),
          '}',
        ),
        seq('=', field('type', $._type)),
      ),
    ),

    interface_method: $ => seq(
      'function',
      field('name', $._member_name),
      field('parameters', $.parameter_list),
      optional(seq('->', field('return_type', $._type))),
      optional($._terminator),
    ),

    type_declaration: $ => seq(
      repeat($.attribute),
      optional('export'),
      'type',
      field('name', $._type_name),
      optional(field('type_parameters', $.type_parameters)),
      '=',
      field('underlying', $._type),
      optional($._terminator),
    ),

    alias_declaration: $ => seq(
      repeat($.attribute),
      optional('export'),
      'alias',
      field('name', $._type_name),
      optional(field('type_parameters', $.type_parameters)),
      '=',
      field('target', $._type),
      optional($._terminator),
    ),

    const_declaration: $ => seq(
      repeat($.attribute),
      optional('export'),
      'const',
      field('name', $._ident_or_ctx),
      optional(seq(':', field('type', $._type))),
      '=',
      field('value', $._expression),
      optional($._terminator),
    ),

    var_declaration: $ => seq(
      repeat($.attribute),
      optional('export'),
      'let',
      optional('mutable'),
      field('name', $._ident_or_ctx),
      optional(seq(':', field('type', $._type))),
      optional(seq('=', field('value', $._expression))),
      optional($._terminator),
    ),

    function_declaration: $ => seq(
      repeat($.attribute),
      optional('export'),
      'function',
      optional(seq(field('receiver', $.receiver), '.')),
      field('name', $._member_name),
      optional(field('type_parameters', $.type_parameters)),
      field('parameters', $.parameter_list),
      optional(seq('->', field('return_type', $._type))),
      field('body', $.block),
    ),

    extern_function_declaration: $ => seq(
      repeat($.attribute),
      optional('export'),
      'extern',
      'function',
      optional(seq(field('receiver', $.receiver), '.')),
      field('name', $._member_name),
      optional(field('type_parameters', $.type_parameters)),
      field('parameters', $.parameter_list),
      optional(seq('->', field('return_type', $._type))),
      optional($._terminator),
    ),

    receiver: $ => seq(
      '(',
      choice(
        seq(optional('mutable'), field('name', $._ident_or_ctx), ':', field('type', $._type)),
        field('type', $._type),
      ),
      ')',
    ),

    type_parameters: $ => seq(
      '<',
      commaSep1($.type_parameter),
      '>',
    ),

    type_parameter: $ => seq(
      field('name', $._type_name),
      optional(seq(':', field('constraint', $._type))),
    ),

    parameter_list: $ => seq(
      '(',
      commaSep($.parameter),
      ')',
    ),

    parameter: $ => choice(
      seq(
        optional('mutable'),
        field('name', $._ident_or_ctx),
        ':',
        field('type', $._type),
        optional('...'),
      ),
      seq(
        field('type', $._type),
        optional('...'),
      ),
    ),

    // =========================================================================
    // Types
    // =========================================================================

    _type: $ => choice(
      $.union_type,
      $._non_union_type,
    ),

    union_type: $ => prec.left(1, seq(
      $._non_union_type,
      repeat1(seq('|', $._non_union_type)),
    )),

    _non_union_type: $ => choice(
      $._simple_type,
      $.function_type,
      $.tuple_type,
    ),

    _simple_type: $ => choice(
      $.type_identifier,
      $.qualified_type,
      $.generic_type,
      $.slice_type,
      $.array_type,
      $.map_type,
      $.pointer_type,
      $.anonymous_struct_type,
      $.inline_interface_type,
      $.parenthesized_type,
    ),

    parenthesized_type: $ => seq('(', $._type, ')'),

    _type_name: $ => $.type_identifier,

    type_identifier: $ => alias($.identifier, 'type_identifier_token'),

    qualified_type: $ => seq(
      field('package', $._ident_or_ctx),
      '::',
      field('name', $.type_identifier),
    ),

    generic_type: $ => seq(
      field('base', choice($.type_identifier, $.qualified_type)),
      $.type_arguments,
    ),

    type_arguments: $ => seq(
      '<',
      commaSep1($._type),
      '>',
    ),

    slice_type: $ => seq('[', field('element', $._type), ']'),

    array_type: $ => seq('[', field('element', $._type), ';', field('length', $._expression), ']'),

    map_type: $ => seq('{', field('key', $._type), ':', field('value', $._type), '}'),

    pointer_type: $ => prec.right(PREC.UNARY, seq('&', field('element', $._non_union_type))),

    tuple_type: $ => seq(
      '(',
      $._type,
      repeat1(seq(',', $._type)),
      optional(','),
      ')',
    ),

    function_type: $ => prec.right(1, seq(
      '(',
      commaSep($._func_type_param),
      ')',
      '->',
      field('return_type', $._non_union_type),
    )),

    _func_type_param: $ => choice(
      seq($._type, optional('...')),
      seq($._ident_or_ctx, ':', $._type, optional('...')),
    ),

    anonymous_struct_type: $ => seq(
      'struct',
      '{',
      commaSep($.struct_field),
      '}',
    ),

    inline_interface_type: $ => seq(
      'interface',
      '{',
      repeat($.interface_method),
      '}',
    ),

    // =========================================================================
    // Statements
    // =========================================================================

    block: $ => seq(
      '{',
      repeat($._statement),
      '}',
    ),

    _statement: $ => choice(
      $.block,
      $.let_statement,
      $.assignment_statement,
      $.return_statement,
      $.if_statement,
      $.when_statement,
      $.while_statement,
      $.loop_statement,
      $.for_statement,
      $.break_statement,
      $.continue_statement,
      $.label_statement,
      $.jump_statement,
      $.defer_statement,
      $.concurrently_statement,
      $.wait_race_statement,
      $.struct_declaration,
      $.interface_declaration,
      $.type_declaration,
      $.alias_declaration,
      $.const_declaration,
      $.expression_statement,
    ),

    let_statement: $ => seq(
      'let',
      choice(
        seq(
          optional('mutable'),
          field('name', $._ident_or_ctx),
          optional(seq(':', field('type', $._type))),
          optional(seq('=', field('value', $._expression))),
        ),
        seq(
          field('pattern', $.tuple_pattern),
          '=',
          field('value', $._expression),
        ),
      ),
      optional($._terminator),
    ),

    tuple_pattern: $ => seq(
      '(',
      commaSep1($.tuple_binding),
      ')',
    ),

    tuple_binding: $ => seq(
      optional('mutable'),
      field('name', $._ident_or_ctx),
    ),

    assignment_statement: $ => seq(
      field('left', $._expression),
      field('operator', choice('=', '+=', '-=', '*=', '/=', '%=', '&=', '|=', '^=', '<<=', '>>=')),
      field('right', $._expression),
      optional($._terminator),
    ),

    return_statement: $ => prec.right(seq(
      'return',
      optional(field('value', $._expression)),
      optional($._terminator),
    )),

    if_statement: $ => seq(
      'if',
      field('condition', $._expression),
      field('consequence', $.block),
      optional(seq('else', field('alternative', choice($.if_statement, $.block)))),
    ),

    when_statement: $ => seq(
      'when',
      optional(seq(field('value', $._expression), 'is')),
      '{',
      repeat($.when_arm),
      '}',
    ),

    when_arm: $ => seq(
      field('pattern', sep1($._pattern, '|')),
      optional(seq('as', field('binding', $._ident_or_ctx))),
      '=>',
      field('body', $.block),
    ),

    _pattern: $ => choice(
      $._type,
      $._expression,
    ),

    while_statement: $ => seq(
      'while',
      field('condition', $._expression),
      field('body', $.block),
    ),

    loop_statement: $ => seq(
      'loop',
      field('body', $.block),
    ),

    for_statement: $ => seq(
      'for',
      choice(
        field('binding', $._ident_or_ctx),
        seq('(', commaSep1($._ident_or_ctx), ')'),
      ),
      'in',
      field('iterable', $._expression),
      field('body', $.block),
    ),

    break_statement: $ => seq(
      'break',
      optional(field('label', $.label)),
      optional($._terminator),
    ),

    continue_statement: $ => seq(
      'continue',
      optional(field('label', $.label)),
      optional($._terminator),
    ),

    label_statement: $ => seq(
      'label',
      field('name', $.label),
      ':',
    ),

    jump_statement: $ => seq(
      'jump',
      field('target', $.label),
      optional($._terminator),
    ),

    defer_statement: $ => seq(
      'defer',
      field('expression', $._expression),
      optional($._terminator),
    ),

    concurrently_statement: $ => seq(
      'concurrently',
      field('body', $.block),
    ),

    wait_race_statement: $ => seq(
      'wait',
      'race',
      '{',
      repeat($.wait_race_arm),
      '}',
    ),

    wait_race_arm: $ => seq(
      field('event', choice(
        '_',
        $.let_statement,
        $.assignment_statement,
        $._expression,
      )),
      '=>',
      field('body', $.block),
    ),

    expression_statement: $ => seq(
      $._expression,
      optional($._terminator),
    ),

    // =========================================================================
    // Expressions
    // =========================================================================

    _expression: $ => choice(
      $.binary_expression,
      $.range_expression,
      $.cast_expression,
      $.unary_expression,
      $._postfix_expression,
    ),

    range_expression: $ => prec.left(PREC.RANGE, seq(
      field('start', $._expression),
      '..<',
      field('end', $._expression),
    )),

    binary_expression: $ => {
      const table = [
        [PREC.OR, 'or'],
        [PREC.AND, 'and'],
        [PREC.COMPARE, choice('==', '!=', '<', '<=', '>', '>=')],
        [PREC.BIT_OR, '|'],
        [PREC.BIT_XOR, '^'],
        [PREC.BIT_AND, '&'],
        [PREC.SHIFT, choice('<<', '>>')],
        [PREC.ADD, choice('+', '-')],
        [PREC.MUL, choice('*', '/', '%')],
      ];
      return choice(...table.map(([p, op]) => prec.left(p, seq(
        field('left', $._expression),
        field('operator', op),
        field('right', $._expression),
      ))));
    },

    cast_expression: $ => prec.left(PREC.CAST, seq(
      field('value', $._expression),
      'as',
      field('type', $._type),
    )),

    unary_expression: $ => prec.right(PREC.UNARY, seq(
      field('operator', choice('-', '+', 'not', '~', '&', '*')),
      field('operand', $._expression),
    )),

    _postfix_expression: $ => choice(
      $.call_expression,
      $.generic_instantiation_expression,
      $.member_expression,
      $.index_expression,
      $.slice_expression,
      $._atom,
    ),

    call_expression: $ => prec.left(PREC.CALL, seq(
      field('function', $._postfix_expression),
      field('arguments', $.argument_list),
    )),

    generic_instantiation_expression: $ => seq(
      field('function', choice($._ident_or_ctx, $.static_path_expression, $.member_expression)),
      field('type_arguments', $.type_arguments),
    ),

    argument_list: $ => seq(
      token.immediate('('),
      commaSep($._expression),
      optional('...'),
      ')',
    ),

    member_expression: $ => prec.left(PREC.CALL, seq(
      field('object', $._postfix_expression),
      '.',
      field('member', $._member_name),
    )),

    index_expression: $ => prec.left(PREC.CALL, seq(
      field('object', $._postfix_expression),
      '[',
      field('index', $._expression),
      ']',
    )),

    slice_expression: $ => prec.left(PREC.CALL, seq(
      field('object', $._postfix_expression),
      '[',
      optional(field('low', $._expression)),
      choice('..<', '..'),
      optional(field('high', $._expression)),
      ']',
    )),

    _atom: $ => choice(
      $.lambda_expression,
      $.static_path_expression,
      $.type_method_call_expression,
      $.struct_literal,
      $.array_literal,
      $.map_literal,
      $.tuple_expression,
      $.parenthesized_expression,
      $.string_literal,
      $.char_literal,
      $.imaginary_literal,
      $.float_literal,
      $.int_literal,
      $.boolean_literal,
      $.nil_literal,
      $._ident_or_ctx,
    ),

    lambda_expression: $ => seq(
      'function',
      field('parameters', $.parameter_list),
      optional(seq('->', field('return_type', $._type))),
      field('body', $.block),
    ),

    static_path_expression: $ => prec.left(PREC.CALL, seq(
      field('base', choice($._ident_or_ctx, $.static_path_expression)),
      '::',
      field('member', $._member_name),
    )),

    type_method_call_expression: $ => prec.left(PREC.CALL, seq(
      field('type', choice(
        $.parenthesized_type,
        $.generic_type,
        $.qualified_type,
        $.type_identifier,
      )),
      '::',
      field('method', $._member_name),
      field('arguments', $.argument_list),
    )),

    struct_literal: $ => prec(PREC.COMPOSITE, choice(
      seq('struct', '{', '}'),
      seq(
        field('type', choice(
          $.type_identifier,
          $.qualified_type,
          $.generic_type,
          $.anonymous_struct_type,
        )),
        '{',
        commaSep($.struct_field_init),
        '}',
      ),
    )),

    struct_field_init: $ => choice(
      seq(field('name', $._member_name), ':', field('value', $._expression)),
      $._expression,
    ),

    array_literal: $ => seq(
      '[',
      commaSep($._expression),
      ']',
    ),

    map_literal: $ => seq(
      '{',
      commaSep($.map_entry),
      '}',
    ),

    map_entry: $ => seq(
      field('key', $._expression),
      ':',
      field('value', $._expression),
    ),

    tuple_expression: $ => seq(
      '(',
      $._expression,
      repeat1(seq(',', $._expression)),
      optional(','),
      ')',
    ),

    parenthesized_expression: $ => seq('(', $._expression, ')'),

    // =========================================================================
    // Literals & Identifiers
    // =========================================================================

    string_literal: $ => seq(
      '"',
      repeat(choice(
        $.escape_sequence,
        token.immediate(prec(2, /[^"\\]+/)),
      )),
      token.immediate(prec(2, '"')),
    ),

    escape_sequence: _ => token.immediate(prec(2, seq(
      '\\',
      choice(
        /[nrt0fvab'"\\]/,
        /x[0-9a-fA-F]{2}/,
        /u[0-9a-fA-F]{4}/,
        /U[0-9a-fA-F]{8}/,
        /[0-7]{3}/,
      ),
    ))),

    char_literal: $ => seq(
      "'",
      choice(
        $.escape_sequence,
        token.immediate(prec(2, /[^'\\\n]/)),
      ),
      token.immediate(prec(2, "'")),
    ),

    label: _ => token(seq("'", /[a-zA-Z_][a-zA-Z0-9_]*/)),

    float_literal: _ => token(choice(
      /0[xX][0-9a-fA-F_]+(\.[0-9a-fA-F_]*)?[pP][+-]?[0-9_]+/,
      /[0-9][0-9_]*\.[0-9][0-9_]*([eE][+-]?[0-9_]+)?/,
      /[0-9][0-9_]*[eE][+-]?[0-9_]+/,
      /\.[0-9][0-9_]*([eE][+-]?[0-9_]+)?/,
    )),

    imaginary_literal: _ => token(seq(
      choice(
        /[0-9][0-9_]*\.[0-9][0-9_]*([eE][+-]?[0-9_]+)?/,
        /[0-9][0-9_]*([eE][+-]?[0-9_]+)?/,
        /\.[0-9][0-9_]*([eE][+-]?[0-9_]+)?/,
      ),
      'i',
    )),

    int_literal: _ => token(choice(
      /0[xX][0-9a-fA-F_]+/,
      /0[bB][01_]+/,
      /0[oO][0-7_]+/,
      /[0-9][0-9_]*/,
    )),

    boolean_literal: _ => choice('true', 'false'),

    nil_literal: _ => 'nil',

    identifier: _ => /[\p{L}_][\p{L}\p{N}_]*/u,

    contextual_keyword: _ => choice(...CONTEXTUAL_KEYWORDS),

    _ident_or_ctx: $ => choice(
      $.identifier,
      alias($.contextual_keyword, $.identifier),
    ),

    _member_name: $ => choice(
      $.identifier,
      alias(choice(
        ...CONTEXTUAL_KEYWORDS,
        'struct',
        'interface',
        'extends',
        'race',
        'jump',
        'architecture',
        'type',
        'any',
        'loop',
        'with',
        'and',
        'or',
        'not',
        'class',
        'enum',
        'module',
        'import',
        'export',
        'const',
        'function',
        'defer',
        'return',
        'break',
        'continue',
        'if',
        'else',
        'when',
        'while',
        'for',
        'let',
        'mutable',
      ), $.identifier),
    ),
  },
});

function commaSep(rule) {
  return optional(commaSep1(rule));
}

function commaSep1(rule) {
  return seq(rule, repeat(seq(',', rule)), optional(','));
}

function sep1(rule, separator) {
  return seq(rule, repeat(seq(separator, rule)));
}

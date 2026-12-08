// Lexical tree-sitter grammar for X: tokens only, intended for syntax highlighting.
const KEYWORDS = [
  'let','mut','mutable','val','var','const','constant','function','fn','func','async','class','struct','enum',
  'extends','trait','interface','implement','implements','impl','abstract','super','type','new','virtual','override',
  'final','static','private','public','protected','pub','module','mod','internal','import','export','return','if','then',
  'else','for','each','in','while','break','continue','match','when','is','where','effect','concurrently','together',
  'record','constructor','perform','operation','await','needs','given','wait','race','timeout','atomic','retry','use',
  'with','throws','try','catch','finally','throw','handle','defer','yield','loop','as','extern','foreign','external',
  'unsafe','can','ref',
];
const OPS = ['and','or','not','eq','ne'];
const TYPES = ['int','uint','i8','i16','i32','i64','isize','u8','u16','u32','u64','usize','float','f32','f64','bool','string','char','void','never','any','Self'];
const kw = (name, list) => list.map(w => [name, w]);

module.exports = grammar({
  name: 'x',
  extras: $ => [/\s/, $.line_comment, $.block_comment],
  word: $ => $.identifier,
  rules: {
    source_file: $ => repeat($._token),
    _token: $ => choice(
      $.keyword, $.word_operator, $.builtin_type, $.boolean, $.null, $.self,
      $.string, $.char, $.number, $.type_identifier, $.identifier,
      $.operator, $.punctuation,
    ),
    line_comment: _ => token(seq('//', /[^\n]*/)),
    block_comment: _ => token(seq('/*', /[^*]*\*+([^/*][^*]*\*+)*/, '/')),
    keyword: _ => choice(...KEYWORDS),
    word_operator: _ => choice(...OPS),
    builtin_type: _ => choice(...TYPES),
    boolean: _ => choice('true', 'false'),
    null: _ => 'null',
    self: _ => 'self',
    string: _ => token(seq('"', repeat(choice(/[^"\\]/, /\\(.|\n)/)), '"')),
    char: _ => token(seq("'", choice(/[^'\\\n]/, /\\./), "'")),
    number: _ => token(choice(
      /0[xX][0-9a-fA-F_]+/, /0[bB][01_]+/, /0[oO][0-7_]+/,
      /[0-9][0-9_]*(\.[0-9][0-9_]*)?([eE][+-]?[0-9]+)?/,
    )),
    type_identifier: _ => /[A-Z][A-Za-z0-9_]*/,
    identifier: _ => /[a-z_][A-Za-z0-9_]*/,
    operator: _ => token(choice(
      '+','-','*','/','%','=','+=','-=','*=','/=','%=','==','!=','<','>','<=','>=','&&','||','!','~','&','|','^',
      '<<','>>','->','=>','::','..','...','..=','?','|>',
    )),
    punctuation: _ => choice('{','}','(',')','[',']',',',';',':','.','@','#'),
  },
});

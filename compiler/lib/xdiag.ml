(* Stable diagnostic codes and message classification for the X CLI.

   Stage 0 keeps the frontend error exceptions (`Ast.Error (pos, message)`)
   unchanged, so codes are assigned at the CLI boundary by matching the
   message template against a fixed, ordered registry.  Codes published in
   `doc/x-diagnostics-schema.md` are stable: never reuse them for a different
   template and never change their meaning.  New templates get new numbers.

   The classifier is deliberately dependency-free (no regex) and is shared by
   `x check`, `x build --json`, `x vet --json` and `x test -vet` diagnostics. *)

type classification = {
  code : string;
  category : string;
  help : string option;
}

let has = Xcli_util.contains_substring
let starts = Xcli_util.has_prefix
let ends = Xcli_util.has_suffix

let sub s m = has ~sub:s m
let pref p m = starts ~prefix:p m
let suff s m = ends ~suffix:s m
let both a b m = a m && b m
let all3 a b c m = a m && b m && c m

type rule = {
  code : string;
  category : string;
  help : string option;
  matches : string -> bool;
}

let rule ?help code category matches = { code; category; help; matches }

let r_parse_expected =
  rule ~help:
    "Check the token at this position; the message names the expected token and the token that was found."
    "XPRS001" "parse"
    (both (sub "expected ") (sub " here, but found "))

let r_parse_unclosed_brace ?(help = Some "Add the missing `}` to close this construct.")
    code needle =
  rule ?help code "parse" (sub needle)

let r_legacy_operator code needle =
  rule ~help:
    "Replace the old notation with the X spelling named in the message."
    code "lex" (sub needle)

let rules : rule list =
  [
    (* ---- `x vet` warnings ------------------------------------------------ *)
    rule ~help:"Add parentheses to make the intended grouping explicit."
      "XVET001" "vet"
      (sub "mixed `<<`/`>>` and `+`/`-` without parentheses");
    rule ~help:"Add parentheses to make the intended grouping explicit."
      "XVET002" "vet"
      (sub "mixed bitwise `&`/`^`/`|` and shift `<<`/`>>` without parentheses");
    rule ~help:"Add parentheses to make the intended grouping explicit."
      "XVET003" "vet"
      (sub "mixed comparison and bitwise `&`/`^`/`|` without parentheses");
    rule ~help:"Add parentheses to make the intended grouping explicit."
      "XVET004" "vet"
      (sub "mixed `and` and `or` without parentheses");
    rule ~help:"Compare one relation at a time and combine the results with `and`."
      "XVET005" "vet"
      (sub "comparison operators cannot be chained in X");
    rule ~help:"Remove the unreachable statement or restructure the control flow."
      "XVET006" "vet"
      (pref "unreachable statement after `");

    (* ---- CLI package patterns / build ----------------------------------- *)
    rule "XCLI001" "cli" (sub "empty package pattern");
    rule "XCLI002" "cli" (both (sub "directory `") (sub "` does not exist"));
    rule "XCLI003" "cli" (both (sub "`") (sub "` is not a directory"));
    rule "XCLI004" "cli" (sub "invalid package pattern `");
    rule "XCLI005" "cli" (sub "` is not an X source file");
    rule "XCLI006" "cli" (both (pref "`") (suff "` does not exist"));
    rule ~help:"Pass a `.x` file path or a package pattern that matches at least one source file."
      "XCLI007" "cli"
      (sub "no X source files matched `");
    rule ~help:
      "Run `x build -n` or `x build -x` to inspect the C compiler command; the X frontend already succeeded."
      "XBLD001" "build"
      (sub "C compiler exited with status ");

    (* ---- IO -------------------------------------------------------------- *)
    rule ~help:"Check that the file path exists and is readable."
      "XIO001" "io"
      (sub "No such file or directory");

    (* ---- lexer ----------------------------------------------------------- *)
    rule ~help:"Write the ASCII X keyword or operator instead of a mathematical symbol."
      "XLEX001" "lex"
      (sub "the mathematical symbol U+");
    rule "XLEX002" "lex" (sub "an underscore in a number must sit between two digits");
    rule "XLEX003" "lex"
      (sub "this number needs at least one digit after its base prefix");
    rule "XLEX004" "lex"
      (sub "this integer literal is too large for a 64-bit integer");
    rule "XLEX005" "lex"
      (sub "a decimal integer may start with 0 only when it is just 0");
    rule "XLEX006" "lex" (sub "this float literal is not valid");
    rule "XLEX007" "lex" (sub "this escape sequence is incomplete");
    rule ~help:"Write exactly two hexadecimal digits after `\\x`, for example `\\x41`."
      "XLEX008" "lex"
      (sub "needs exactly two hexadecimal digits");
    rule "XLEX009" "lex"
      (both (sub "needs exactly ") (sub "hexadecimal digits"));
    rule "XLEX010" "lex"
      (sub "this Unicode escape is not a valid Unicode scalar value");
    rule "XLEX011" "lex" (sub "is not an escape sequence; use one of");
    rule ~help:"Add the closing `\"` before the end of the literal."
      "XLEX012" "lex"
      (sub "this string literal is not closed; add a closing");
    rule ~help:"Close the string literal before the line break."
      "XLEX013" "lex"
      (sub "a string literal cannot cross a line; close it before the line break");
    rule "XLEX014" "lex" (sub "string interpolation is missing its closing");
    rule ~help:"Add `*/` to close the block comment."
      "XLEX015" "lex"
      (sub "this block comment is not closed; add `*/`");
    rule "XLEX016" "lex"
      (sub "a character literal cannot cross a line; close it with");
    rule ~help:"Add `'` to close the character literal."
      "XLEX017" "lex"
      (sub "this character literal is not closed; add");
    rule ~help:"Add a closing backtick to end the raw string."
      "XLEX018" "lex"
      (sub "this raw string is not closed; add a closing backtick");
    rule "XLEX021" "lex"
      (sub "a character literal must contain exactly one character before `'`");
    rule "XLEX019" "lex"
      (sub "a character literal must contain exactly one character");
    rule "XLEX020" "lex" (sub "a character literal must stay on one line");
    rule "XLEX022" "lex"
      (sub "a single `}` in a string is not allowed; write `}}` for a literal brace");
    rule ~help:
      "Use `until` for an exclusive bound or `through` for an inclusive bound; slices are `from start until/through end`."
      "XLEX023" "lex"
      (sub "is not X notation; use `until` (exclusive) or `through` (inclusive)");
    rule ~help:"Use `+=` or `-=` instead of `++`/`--`."
      "XLEX024" "lex"
      (sub "write `x += 1` or `x -= 1`");
    r_legacy_operator "XLEX025" "use the word `and` instead of `&&`";
    r_legacy_operator "XLEX026" "use the word `or` instead of `||`";
    r_legacy_operator "XLEX027" "use `!=` for not-equal comparisons";
    r_legacy_operator "XLEX028" "use `.` instead of `::` to name a member";
    r_legacy_operator "XLEX029"
      "X has no `:=`; declare a binding with `let name = value`";
    r_legacy_operator "XLEX030"
      "use `channel.send(value)` and `channel.receive()` instead of `<-`";
    r_legacy_operator "XLEX031"
      "X has no `&^` operator; combine `&` and `~` explicitly";
    r_legacy_operator "XLEX032"
      "use the word `not` instead of `!` (X keeps `!=` for not-equal)";
    rule "XLEX033" "lex"
      (sub "cannot appear outside a string or character literal");
    rule ~help:"Remove or replace the character; the message names the Unicode code point."
      "XLEX034" "lex"
      (sub "is not part of the X language here");

    (* ---- parser ---------------------------------------------------------- *)
    r_parse_expected;
    rule "XPRS002" "parse"
      (sub "expected `>` to close the type arguments, found `>=`");
    rule "XPRS003" "parse" (sub "expected a literal");
    rule "XPRS004" "parse"
      (sub "an asm string literal cannot contain interpolation");
    rule "XPRS005" "parse"
      (both (pref "inline asm `") (sub "is specified more than once"));
    rule "XPRS006" "parse"
      (sub "expected `outputs:`, `inputs:`, or `clobbers:` in inline asm");
    rule "XPRS007" "parse"
      (sub "a one-element tuple with a trailing comma is not part of X");
    rule "XPRS008" "parse" (sub "a tuple binding needs at least one name");
    rule "XPRS009" "parse" (sub "an empty pattern `()` is not supported");
    r_parse_unclosed_brace "XPRS010" "this block is not closed; add `}`";
    r_parse_unclosed_brace "XPRS011"
      "this `when` block is not closed; add `}`";
    r_parse_unclosed_brace "XPRS012"
      "this `wait for any` block is not closed; add `}`";
    rule "XPRS013" "parse"
      (sub "labels belong only before `while`, `loop`, or `for` loops");
    r_parse_unclosed_brace "XPRS014"
      "this record declaration is not closed; add `}`";
    r_parse_unclosed_brace "XPRS015"
      "this choice declaration is not closed; add `}`";
    r_parse_unclosed_brace ~help:(Some "Add the missing `)` to close the variant field list.")
      "XPRS016" "this variant field list is not closed; add `)`";
    r_parse_unclosed_brace "XPRS017"
      "this interface declaration is not closed; add `}`";
    rule "XPRS018" "parse"
      (sub "`naked` applies only to function declarations");
    rule "XPRS019" "parse" (sub "`module` cannot be exported");
    rule "XPRS020" "parse" (sub "`import` cannot be exported");
    rule "XPRS021" "parse"
      (sub "an import path string cannot contain interpolation");
    rule "XPRS022" "parse" (sub "`asm` cannot be exported");
    rule "XPRS023" "parse"
      (sub "global asm accepts only a template string");
    rule ~help:"Use `when value is { pattern -> ... }` instead."
      "XPRS024" "parse"
      (sub "X does not provide `if let`; use `when` with explicit patterns instead");
    rule ~help:"Rewrite the declaration with the current X keyword named in the message."
      "XPRS025" "parse"
      (sub "is old X syntax;");
    rule "XPRS026" "parse"
      (sub "a `module` line belongs at the top of the file, before imports and declarations");

    (* ---- interface checks ------------------------------------------------ *)
    rule "XIFC001" "interface"
      (all3 (sub "declares type parameter `") (sub "`") (sub "more than once"));
    rule "XIFC002" "interface"
      (sub "must declare `self` as its first parameter");
    rule "XIFC003" "interface" (sub "has duplicate parameter `");
    rule "XIFC004" "interface"
      (sub "parameter count mismatch (interface has");
    rule "XIFC005" "interface" (sub "receiver mismatch at parameter");
    rule "XIFC006" "interface"
      (sub "receiver mutability mismatch (interface expects");
    rule "XIFC008" "interface"
      (sub "return type mismatch (interface expects");
    rule "XIFC007" "interface"
      (both (sub "type mismatch (interface expects") (sub "record has"));
    rule ~help:"Add the missing method to the `<Interface>Impl` record or remove the interface implementation convention."
      "XIFC009" "interface"
      (both (sub "does not implement interface `") (sub "missing method"));
    rule "XIFC010" "interface"
      (both (sub "has a `where` constraint for `")
         (sub "is not one of its type parameters"));
    rule "XIFC011" "interface"
      (both (sub "` constraint with no bound type") (sub "where"));
    rule "XIFC012" "interface"
      (sub "has more than one `where` constraint for");
    rule "XIFC013" "interface"
      (sub "cannot take type arguments; write");
    rule "XIFC014" "interface"
      (sub "takes no type arguments but got");
    rule "XIFC015" "interface"
      (all3 (sub "type `") (sub "type argument") (sub "but got"));
    rule "XIFC016" "interface"
      (both (sub "declares method `") (sub "more than once"));
    rule "XIFC017" "interface" (sub "declares `self` more than once");
    rule ~help:"Remove or rename the duplicate interface declaration."
      "XIFC018" "interface"
      (sub "is declared more than once (first declaration at line");

    (* ---- shared static type mismatch (interface_check + lower) ---------- *)
    rule ~help:"Convert the value explicitly with `as <type>`, or change the expected type."
      "XTYP001" "type"
      (all3 (sub "expects `") (sub " but got `")
         (sub " for an explicit conversion"));

    (* ---- module / import resolution ------------------------------------- *)
    rule ~help:"Export the symbol from its module or import the module that provides it."
      "XMOD001" "module"
      (sub "is private (not exported)");
    rule "XMOD002" "module"
      (all3 (sub "unknown module `") (sub " in type `") (sub "module"));
    rule "XMOD003" "module" (sub "has no type named `");
    rule "XMOD004" "module" (sub "has no function named `");
    rule "XMOD005" "module" (sub "has no symbol named `");
    rule "XMOD006" "module" (sub "has no constant named `");
    rule "XMOD007" "module" (sub "has no choice type named `");
    rule "XMOD008" "module"
      (all3 (sub "unknown module `") (sub " in pattern") (sub "module"));
    rule ~help:"Check the import path and the `-I` module search directories."
      "XMOD009" "module"
      (both (pref "unknown module `") (suff "`"));
    rule "XMOD010" "module"
      (sub "duplicate module basename found");
    rule "XMOD011" "module" (sub "circular import involving module `");
    rule "XMOD012" "module"
      (both (sub "module name `") (sub "collides between"));
    rule "XMOD013" "module" (sub "cannot read module `");
    rule "XMOD014" "module" (sub "declares itself as `");
    rule "XMOD015" "module"
      (sub "is already used by another import");

    (* ---- lowering: names, mutability, calls ----------------------------- *)
    rule ~help:"Choose a new name or wrap the declaration in an inner block."
      "XLOW001" "name"
      (sub "is already declared in this block; choose a new name");
    rule ~help:"Declare the binding with `let mutable` or remove the assignment."
      "XLOW002" "mutability"
      (all3 (pref "cannot change `") (sub " because ")
         (sub "is not declared with `let mutable`"));
    rule ~help:"Declare the binding with `let mutable` or remove the assignment."
      "XLOW003" "mutability"
      (all3 (pref "cannot assign to `") (sub " because ")
         (sub "is not declared with `let mutable`"));
    rule ~help:"Constants cannot be reassigned; use a `let mutable` binding."
      "XLOW004" "mutability"
      (pref "cannot assign to constant `");
    rule ~help:"Mark the method `mutable self` if it must modify `self`."
      "XLOW005" "mutability"
      (sub "this method was not declared with `mutable self`");
    rule "XLOW006" "type" (sub "unknown basic type `");
    rule "XLOW007" "type" (sub "a union type cannot be used here directly");
    rule "XLOW008" "type" (sub "a union type needs at least one member");
    rule "XLOW009" "type" (sub "empty union type");
    rule "XLOW010" "call" (sub "takes positional arguments only");
    rule ~help:"Pass the number of arguments named in the message; named arguments use `name: value`."
      "XLOW011" "call"
      (all3 (sub " expects ") (sub " argument") (sub " given"));
    rule "XLOW012" "name" (sub "unknown built-in function `");
    rule "XLOW013" "call"
      (sub "positional arguments must come before named arguments");
    rule "XLOW014" "call" (pref "too many arguments for ");
    rule "XLOW015" "call" (sub " has no parameter named `");
    rule "XLOW016" "call"
      (both (pref "the argument for `") (sub "is given more than once"));
    rule ~help:"Pass every required parameter or give the parameter a default value."
      "XLOW017" "call"
      (pref "missing argument `");
    rule ~help:"Declare the name before using it, or check its spelling and imports."
      "XLOW018" "name"
      (pref "unknown name `");
    rule "XLOW019" "name" (sub "`self` can only be used inside a method");
    rule "XLOW020" "type"
      (sub "`as` needs a single target type, not a union");
    rule "XLOW021" "call"
      (sub "Channel creation takes no arguments");
    rule "XLOW022" "type"
      (sub "is a choice type; construct a variant with");
    rule "XLOW023" "name" (pref "unknown function or type `");
    rule ~help:"Use one of the variants declared by this choice type."
      "XLOW024" "name"
      (both (pref "choice `") (sub "has no variant named `"));
    rule "XLOW025" "type" (sub "cannot send on a receive-only");
    rule "XLOW026" "call"
      (sub "channel `.send(value)` takes a positional argument");
    rule "XLOW027" "call"
      (sub "channel `.send(value)` expects exactly one value argument");
    rule "XLOW028" "type" (sub "cannot receive from a send-only");
    rule "XLOW029" "call" (sub "channel `.receive()` takes no arguments");
    rule ~help:"Declare the receiver with `let mutable` or make the method non-mutating."
      "XLOW030" "mutability"
      (sub "changes its receiver, but");
    rule ~help:"Mark the method `mutable self` if it must modify `self`."
      "XLOW031" "mutability"
      (sub "method changes `self`, but this method is not declared with `mutable self`");
    rule "XLOW032" "call"
      (all3 (sub " needs ") (sub "field") (sub "construct it with"));
    rule "XLOW033" "asm"
      (sub "`naked_asm` can only be used inside a `naked function`");
    rule "XLOW034" "asm"
      (sub "asm in a naked function cannot have operands or clobbers");
    rule "XLOW035" "asm" (sub "an asm output constraint cannot be empty");
    rule "XLOW036" "asm"
      (sub "an asm output constraint must start with");
    rule "XLOW037" "asm"
      (sub "an inline asm output must be a mutable variable");
    rule "XLOW038" "asm"
      (both (sub "inline asm output `") (sub "must be declared with `let mutable`"));
    rule "XLOW039" "asm"
      (sub "inline asm output cannot target a captured mutable variable");
    rule "XLOW040" "asm" (sub "unknown inline asm output variable `");
    rule "XLOW041" "asm" (sub "an asm input constraint cannot be empty");
    rule "XLOW042" "asm"
      (sub "an inline asm operand must be an integer, float, boolean, or character");
    rule "XLOW043" "asm" (sub "an asm clobber cannot be empty");
    rule "XLOW044" "name" (sub "an anonymous function cannot declare `self`");
    rule "XLOW045" "call"
      (sub "anonymous functions with default parameter values are not supported yet");
    rule "XLOW046" "call"
      (sub "has default parameters and cannot be used as a function value yet");
    rule "XLOW047" "call"
      (sub "record methods cannot be used as first-class function values yet");
    rule "XLOW048" "control"
      (sub "`break`/`continue` can only be used inside a loop");
    rule "XLOW049" "control" (pref "no enclosing loop is labeled `");
    rule "XLOW050" "control"
      (sub "a `for` loop has one or two binding names");
    rule "XLOW051" "pattern"
      (sub "a string pattern cannot contain interpolation");
    rule "XLOW052" "pattern"
      (sub "must be a qualified type.variant name");
    rule "XLOW053" "pattern"
      (sub "write a constructor pattern as");
    rule "XLOW054" "pattern"
      (both (sub "unknown choice type `") (sub " in pattern"));
    rule "XLOW055" "call" (sub "has no field named `");
    rule "XLOW056" "call" (sub "too many positional fields for variant `");
    rule "XLOW057" "mutability"
      (sub "the left side of an assignment must be");
    rule "XLOW058" "control"
      (sub "a label can only be attached to a");
    rule "XLOW059" "control"
      (sub "`concurrently` can only appear inside a function body");
    rule "XLOW060" "control"
      (sub "`wait for any` needs at least one clause");
    rule "XLOW061" "name"
      (sub "is declared more than once in this module");
    rule "XLOW062" "name"
      (both (pref "constant `") (sub "cannot refer to itself"));
    rule ~help:"Move the referenced constant above this declaration."
      "XLOW063" "name"
      (both (pref "constant `") (sub "before it is defined; move"));
    rule "XLOW064" "type" (sub "cyclic type alias involving `");
    rule "XLOW065" "name" (both (pref "unknown type `") (suff "`"));
    rule ~help:"Define `function main() { ... }` as the program entry point."
      "XLOW066" "entry"
      (sub "the program needs a `main` function");
    rule "XLOW067" "control"
      (sub "`let` binding is only allowed with `receive()`");
    rule "XLOW068" "control"
      (sub "a `wait for any` clause must be a channel");
    rule "XLOW069" "pattern" (sub "is bound twice in a pattern");
    rule "XLOW070" "name"
      (sub "is a built-in name and cannot be redeclared");
    rule "XLOW071" "name"
      (both (pref "field `") (sub "appears twice in record `"));
    rule "XLOW072" "name"
      (both (pref "method `") (sub "appears twice in record `"));
    rule "XLOW073" "name"
      (both (pref "variant `") (sub "appears twice in choice `"));
    rule "XLOW074" "name"
      (both (pref "field `") (sub "appears twice in variant `"));
    rule "XLOW075" "asm"
      (sub "a naked function needs at least one asm statement");
    rule "XLOW076" "asm"
      (sub "a naked function body may contain only asm statements");
    rule ~help:"`main` takes no parameters; read arguments with `argument_integer`."
      "XLOW077" "entry"
      (sub "`main` must not take parameters");
    rule "XLOW078" "pattern"
      (sub "a `when` branch needs at least one pattern");
    rule "XLOW079" "pattern"
      (sub "all patterns in one `when` branch must bind the same set of names");

    (* ---- internal invariants --------------------------------------------- *)
    rule ~help:"This is an internal compiler invariant failure; please report the input file."
      "XINT001" "internal"
      (pref "internal: ");
  ]

let unwrap_module_wrapper msg =
  let prefix = "in module `" in
  if starts ~prefix msg then
    match Xcli_util.find_substring ~sub:"): " msg with
    | Some i ->
        let start = i + 3 in
        Some (String.sub msg start (String.length msg - start))
    | None -> None
  else None

let fallback ~phase =
  match phase with
  | "parse" | "lex" -> { code = "XPRS999"; category = "parse"; help = None }
  | "load" | "import" -> { code = "XMOD999"; category = "module"; help = None }
  | "interface" -> { code = "XIFC999"; category = "interface"; help = None }
  | "lower" -> { code = "XLOW999"; category = "lower"; help = None }
  | "vet" -> { code = "XVET999"; category = "vet"; help = None }
  | "io" -> { code = "XIO001"; category = "io"; help = Some "Check that the file path exists and is readable." }
  | "cli" -> { code = "XCLI999"; category = "cli"; help = None }
  | "build" -> { code = "XBLD999"; category = "build"; help = None }
  | _ -> { code = "XINT999"; category = "internal"; help = None }

let classify ?(phase = "") message =
  let msg =
    match unwrap_module_wrapper message with
    | Some inner -> inner
    | None -> message
  in
  let rec search = function
    | [] -> fallback ~phase
    | r :: rest ->
        if r.matches msg then
          { code = r.code; category = r.category; help = r.help }
        else search rest
  in
  search rules

(* The duplicate-interface diagnostic names the first declaration in prose;
   expose it as structured related information while keeping the legacy
   message unchanged. *)
let related_from_message ~file message =
  match Xcli_util.find_substring ~sub:"first declaration at line " message with
  | None -> []
  | Some i ->
      let marker = "first declaration at line " in
      let start = i + String.length marker in
      let rest = String.sub message start (String.length message - start) in
      (try
         Scanf.sscanf rest "%d, column %d)" (fun line column ->
             [
               {
                 Xcli_json.r_file = file;
                 r_line = line;
                 r_column = column;
                 r_message = "first declaration is here";
               };
             ])
       with _ -> [])

let make_diag ?(phase = "") ?code ?category ?help ?related ?notes ?end_line
    ?end_column ~severity ~file ~line ~column ~message () =
  let c = classify ~phase message in
  let code = match code with Some v -> v | None -> c.code in
  let category = match category with Some v -> v | None -> c.category in
  let help = match help with Some v -> Some v | None -> c.help in
  let related =
    match related with
    | Some rs -> rs
    | None -> related_from_message ~file message
  in
  Xcli_json.make_diag ~severity ~file ~line ~column ~message ~code ~category
    ?help ?notes ?end_line ?end_column ~related ()

let error_diag ?phase ?code ?category ?help ?related ?notes ?end_line
    ?end_column ~file ~line ~column ~message () =
  make_diag ?phase ?code ?category ?help ?related ?notes ?end_line ?end_column
    ~severity:"error" ~file ~line ~column ~message ()

let warning_diag ?phase ?code ?category ?help ?related ?notes ?end_line
    ?end_column ~file ~line ~column ~message () =
  make_diag ?phase ?code ?category ?help ?related ?notes ?end_line ?end_column
    ~severity:"warning" ~file ~line ~column ~message ()

-- | Recursive-descent parser for X (see SPEC.md).
-- Newlines are significant only as soft statement separators: expressions
-- stop at a newline unless an operator or a closing delimiter continues them.
module Parser (parseProgram) where

import Ast
import Lexer
import Data.Char (isUpper)

type P a = [Token] -> Either String (a, [Token])

-- Segments of a string literal with $-interpolation.
data Seg = SLit String | SVar String | SExprStr String

isSep :: Token -> Bool
isSep TokNewline = True
isSep (TokSym ";") = True
isSep _ = False

skipNLs :: [Token] -> [Token]
skipNLs = dropWhile (\t -> t == TokNewline)

dropSeps :: [Token] -> [Token]
dropSeps = dropWhile isSep

errAt :: String -> Token -> String
errAt msg t = msg ++ ", got " ++ show t

parseProgram :: [Token] -> Either String Program
parseProgram toks = go [] toks
  where
    go acc ts0 =
      let ts = dropSeps ts0
      in case ts of
           TokEOF : _ -> Right (Program (reverse acc))
           [] -> Right (Program (reverse acc))
           _ -> case parseTop ts of
                  Left e -> Left e
                  Right (d, ts')
                    | length ts' >= length ts -> Left ("parser made no progress at " ++ show (head ts))
                    | otherwise -> go (d : acc) ts'

parseTop :: P Decl
parseTop ts =
  case stripMods ts of
    (ts1, False) -> parseTopInner ts1
    (ts1, True) -> parseTopInner ts1
  where
    stripMods [] = ([], False)
    stripMods (TokIdent kw : r) | kw `elem` ["export","public","private","static","async"] =
      let (r', _) = stripMods r in (r', True)
    stripMods (TokSym "@" : TokIdent _ : r) = stripMods r
    stripMods (TokSym "#" : r) = stripMods (dropUntilSym "]" r)
    stripMods t = (t, False)
    dropUntilSym _ [] = []
    dropUntilSym s (x : xs) = if x == TokSym s then xs else dropUntilSym s xs

parseTopInner :: P Decl
parseTopInner ts =
  case ts of
    TokIdent "import" : r -> Right (dummy, dropUntilNL r)
    TokIdent "module" : TokIdent _ : r -> Right (dummy, r)
    TokIdent "module" : r -> Right (dummy, r)
    TokIdent "record" : r -> parseRecord r
    TokIdent "enum" : r -> parseEnum r
    TokIdent "function" : r -> parseFunction r
    TokIdent "type" : TokIdent _ : TokSym "=" : r ->
      case parseType r of
        Left e -> Left e
        Right (_, r') -> Right (dummy, r')
    TokIdent "class" : r -> Right (dummy, skipBalanced r)
    TokIdent "trait" : r -> Right (dummy, skipBalanced r)
    TokIdent "implement" : r -> Right (dummy, skipBalanced r)
    _ -> case parseStmt ts of
           Left e -> Left e
           Right (s, r) -> Right (DStmt s, r)
  where
    dummy = DStmt (SExpr EUnit)
    dropUntilNL [] = []
    dropUntilNL (x : xs)
      | x == TokNewline || x == TokSym ";" = xs
      | otherwise = dropUntilNL xs
    skipBalanced [] = []
    skipBalanced (TokSym "{" : r) = goBraces 1 r
    skipBalanced (_ : r) = skipBalanced r
    goBraces 0 r = r
    goBraces _ [] = []
    goBraces n (TokSym "{" : r) = goBraces (n + 1) r
    goBraces n (TokSym "}" : r) = goBraces (n - 1) r
    goBraces n (_ : r) = goBraces n r

skipGenerics :: [Token] -> [Token]
skipGenerics (TokSym "<" : r) = go 1 r
  where
    go 0 t = t
    go _ [] = []
    go n (TokSym "<" : t) = go (n + 1) t
    go n (TokSym ">" : t) = go (n - 1) t
    go n (_ : t) = go n t
skipGenerics t = t

expectSym :: String -> P ()
expectSym s ts =
  case skipNLs ts of
    TokSym x : r | x == s -> Right ((), r)
    t : _ -> Left (errAt ("expected '" ++ s ++ "'") t)
    [] -> Left "unexpected end of input"

expectIdent :: P String
expectIdent ts =
  case skipNLs ts of
    TokIdent n : r -> Right (n, r)
    t : _ -> Left (errAt "expected identifier" t)
    [] -> Left "unexpected end of input"

atSym :: String -> [Token] -> Bool
atSym s ts = case skipNLs ts of
  TokSym x : _ -> x == s
  _ -> False

parseFunction :: P Decl
parseFunction ts = do
  (name, ts1) <- expectIdent ts
  (params, ts2) <- parseParams ts1
  (ret, ts3) <- parseRetType ts2
  let ts4 = skipNLs ts3
  case ts4 of
    TokSym "=" : r -> case parseExpr r of
      Left e -> Left e
      Right (e, r') -> Right (DFunction name params ret (Right e), r')
    TokSym "{" : _ -> case parseBlockStmts ts4 of
      Left e -> Left e
      Right (stmts, r') -> Right (DFunction name params ret (Left stmts), r')
    _ -> Right (DFunction name params ret (Right EUnit), ts4)
  where
    parseRetType t =
      case skipNLs t of
        TokSym "->" : r -> case parseType r of
          Left e -> Left e
          Right (ty, r') -> Right (Just ty, r')
        TokSym ":" : r -> case parseType r of
          Left e -> Left e
          Right (ty, r') -> Right (Just ty, r')
        _ -> Right (Nothing, t)

parseParams :: P [Param]
parseParams ts = do
  (_, ts1) <- expectSym "(" ts
  go ts1
  where
    go t =
      let t0 = skipNLs t
      in case t0 of
           TokSym ")" : r -> Right ([], r)
           TokIdent name : r ->
             let (ann, r1) = case r of
                   TokSym ":" : r' -> case parseType r' of
                     Right (ty, rr) -> (Just ty, rr)
                     Left _ -> (Nothing, r')
                   _ -> (Nothing, r)
                 r2 = case skipNLs r1 of
                        TokSym "=" : rr -> case parseExpr rr of
                          Right (_, rr') -> rr'
                          Left _ -> rr
                        other -> other
             in case skipNLs r2 of
                  TokSym "," : r3 -> case go r3 of
                    Left e -> Left e
                    Right (ps, r4) -> Right ((name, ann) : ps, r4)
                  TokSym ")" : r3 -> Right ([(name, ann)], r3)
                  other -> Left (errAt "expected ',' or ')' in parameter list" (case other of { (x:_) -> x; [] -> TokEOF }))
           t0' : _ -> Left (errAt "expected parameter name" t0')
           [] -> Left "unterminated parameter list"

parseType :: P XType
parseType ts =
  case skipNLs ts of
    TokSym "[" : r -> do
      (inner, r1) <- parseType r
      case skipNLs r1 of
        TokSym ";" : r2 ->
          case skipNLs r2 of
            TokInt n : r3 -> case skipNLs r3 of
              TokSym "]" : r4 -> Right (TFixedArray inner (fromInteger n), r4)
              t : _ -> Left (errAt "expected ']' after fixed array size" t)
              [] -> Left "unterminated fixed array type"
            t : _ -> Left (errAt "expected array size" t)
            [] -> Left "unterminated fixed array type"
        TokSym "]" : r2 -> Right (TArray inner, r2)
        t : _ -> Left (errAt "expected ']' in array type" t)
        [] -> Left "unterminated array type"
    TokSym "(" : r -> do
      (tys, r1) <- goList r
      Right (case tys of { [t] -> t; _ -> TTuple tys }, r1)
    TokIdent name : r ->
      case skipNLs r of
        TokSym "<" : r1 ->
          case goList r1 of
            Left e -> Left e
            Right (args, r2) -> Right (TGeneric name (case args of { (a:_) -> a; [] -> TUnit }), r2)
        _ -> let (ws, r') = collectWords r in Right (normalizeType name ws, r')
    t : _ -> Left (errAt "expected type" t)
    [] -> Left "unexpected end of input in type"
  where
    goList t =
      let t0 = skipNLs t
      in if atSym ">" t0 || atSym ")" t0
           then Right ([], consumeClose t0)
           else case parseType t0 of
                  Left e -> Left e
                  Right (ty, r1) ->
                    case skipNLs r1 of
                      TokSym "," : r2 -> case goList r2 of
                        Left e -> Left e
                        Right (rest, r3) -> Right (ty : rest, r3)
                      other -> Right ([ty], consumeClose other)
    consumeClose t =
      case skipNLs t of
        TokSym ">" : r -> r
        TokSym ")" : r -> r
        _ -> t
    collectWords t = goWords [] t
      where
        goWords acc t0 =
          case t0 of
            TokIdent w : r | w `notElem` typeStopWords -> goWords (acc ++ [w]) r
            TokInt n : r -> goWords (acc ++ [show n]) r
            TokSym "-" : TokIdent w : r -> goWords (acc ++ ["-" ++ w]) r
            TokSym "-" : TokInt n : r -> goWords (acc ++ ["-" ++ show n]) r
            _ -> (acc, t0)
    typeStopWords = ["function","let","mutable","if","else","when","while","for","in","return","then","is","as","and","or","not","eq","ne"]
    normalizeType name words =
      let allWords = name : words
          lowered = map lowerStr allWords
      in if "integer" `elem` lowered || "int" `elem` lowered || any (`elem` ["i8","i16","i32","i64","i128"]) lowered
           then TInt
         else if "float" `elem` lowered || "decimal" `elem` lowered || any (`elem` ["f32","f64","f16","f128"]) lowered
           then TFloat
         else if "boolean" `elem` lowered || "bool" `elem` lowered
           then TBool
         else if "string" `elem` lowered || "str" `elem` lowered
           then TString
         else if "character" `elem` lowered || "char" `elem` lowered
           then TChar
         else if "unit" `elem` lowered || "void" `elem` lowered || "nothing" `elem` lowered
           then TUnit
         else TNamed name
    lowerStr = map lowerChar
    lowerChar c = if c >= 'A' && c <= 'Z' then toEnum (fromEnum c + 32) else c

parseRecord :: P Decl
parseRecord ts = do
  (name, ts1) <- expectIdent ts
  let ts2 = skipGenerics (skipNLs ts1)
  (_, ts3) <- expectSym "{" ts2
  (fields, ts4) <- go ts3
  Right (DRecord name fields, ts4)
  where
    go t =
      let t0 = dropWhile (\x -> isSep x || x == TokSym ",") t
      in case t0 of
           TokSym "}" : r -> Right ([], r)
           TokIdent fname : r ->
             case skipNLs r of
               TokSym ":" : r1 -> case parseType r1 of
                 Left e -> Left e
                 Right (ty, r2) -> case go r2 of
                   Left e -> Left e
                   Right (fs, r3) -> Right ((fname, ty) : fs, r3)
               other -> Left (errAt "expected ':' in record field" (case other of {(x:_) -> x; [] -> TokEOF}))
           x : _ -> Left (errAt "expected record field or '}'" x)
           [] -> Left "unterminated record declaration"

parseEnum :: P Decl
parseEnum ts = do
  (name, ts1) <- expectIdent ts
  let ts2 = skipGenerics (skipNLs ts1)
  (_, ts3) <- expectSym "{" ts2
  (variants, ts4) <- go ts3
  Right (DEnum name variants, ts4)
  where
    go t =
      let t0 = dropWhile (\x -> isSep x || x == TokSym ",") t
      in case t0 of
           TokSym "}" : r -> Right ([], r)
           TokIdent vname : r ->
             let (ftys, r1) = case skipNLs r of
                   TokSym "(" : r' -> parseFieldTypes r'
                   other -> ([], other)
             in case go r1 of
                  Left e -> Left e
                  Right (vs, r2) -> Right ((vname, ftys) : vs, r2)
           x : _ -> Left (errAt "expected enum variant or '}'" x)
           [] -> Left "unterminated enum declaration"
    parseFieldTypes t =
      let t0 = skipNLs t
      in case t0 of
           TokSym ")" : r -> ([], r)
           TokIdent _ : TokSym ":" : r -> case parseType r of
             Right (ty, r1) -> let (rest, r2) = afterComma r1 in (ty : rest, r2)
             Left _ -> ([], t)
           _ -> case parseType t0 of
                  Right (ty, r1) -> let (rest, r2) = afterComma r1 in (ty : rest, r2)
                  Left _ -> ([], t)
    afterComma t =
      case skipNLs t of
        TokSym "," : r -> parseFieldTypes r
        TokSym ")" : r -> ([], r)
        other -> ([], other)

parseBlockStmts :: P [Stmt]
parseBlockStmts ts = do
  (_, ts1) <- expectSym "{" ts
  go [] ts1
  where
    go acc t0 =
      let t = dropSeps t0
      in case t of
           TokSym "}" : r -> Right (reverse acc, r)
           [] -> Left "unterminated block"
           TokEOF : _ -> Left "unterminated block"
           _ -> case parseStmt t of
                  Left e -> Left e
                  Right (s, r) | length r >= length t -> Left "parser made no progress in block"
                               | otherwise -> go (s : acc) r

parseStmt :: P Stmt
parseStmt ts =
  case skipNLs ts of
    TokIdent "let" : r -> parseLet False r
    TokIdent "constant" : r -> parseConst r
    TokIdent "const" : r -> parseConst r
    TokIdent "return" : r ->
      case r of
        [] -> Right (SReturn EUnit, [])
        TokNewline : r' -> Right (SReturn EUnit, r')
        TokSym ";" : r' -> Right (SReturn EUnit, r')
        TokSym "}" : _ -> Right (SReturn EUnit, r)
        TokEOF : _ -> Right (SReturn EUnit, r)
        _ -> case parseExpr r of
               Left e -> Left e
               Right (e, r') -> Right (SReturn e, r')
    TokIdent "break" : r -> Right (SBreak, r)
    TokIdent "continue" : r -> Right (SContinue, r)
    TokIdent "while" : r -> case parseExpr r of
      Left e -> Left e
      Right (cond, r1) -> case parseBlockStmts r1 of
        Left e -> Left e
        Right (body, r2) -> Right (SWhile cond body, r2)
    TokIdent "for" : r -> case expectIdent r of
      Left e -> Left e
      Right (var, r1) ->
        case skipNLs r1 of
          TokIdent "in" : r2 -> case parseExpr r2 of
            Left e -> Left e
            Right (iter, r3) -> case parseBlockStmts r3 of
              Left e -> Left e
              Right (body, r4) -> Right (SFor var iter body, r4)
          t : _ -> Left (errAt "expected 'in' in for statement" t)
          [] -> Left "unexpected end in for statement"
    TokIdent "defer" : r -> case parseExpr r of
      Left e -> Left e
      Right (e, r1) -> Right (SDefer e, r1)
    _ -> parseStmtOrExpr ts

parseLet :: Bool -> P Stmt
parseLet mut0 ts = do
  let (mut, ts1) = case skipNLs ts of
        TokIdent "mutable" : r -> (True, r)
        other -> (mut0, other)
  (name, ts2) <- expectIdent ts1
  let (ann, ts3) = case skipNLs ts2 of
        TokSym ":" : r -> case parseType r of
          Right (ty, rr) -> (Just ty, rr)
          Left _ -> (Nothing, r)
        other -> (Nothing, other)
  case skipNLs ts3 of
    TokSym "=" : r -> case parseExpr r of
      Left e -> Left e
      Right (e, r') -> Right (SLet mut name ann e, r')
    _ -> Right (SLet mut name ann EUnit, ts3)

parseConst :: P Stmt
parseConst ts = do
  (name, ts2) <- expectIdent ts
  let (ann, ts3) = case skipNLs ts2 of
        TokSym ":" : r -> case parseType r of
          Right (ty, rr) -> (Just ty, rr)
          Left _ -> (Nothing, r)
        other -> (Nothing, other)
  case skipNLs ts3 of
    TokSym "=" : r -> case parseExpr r of
      Left e -> Left e
      Right (e, r') -> Right (SConst name ann e, r')
    _ -> Right (SConst name ann EUnit, ts3)

parseStmtOrExpr :: P Stmt
parseStmtOrExpr ts = case parseExpr ts of
  Left e -> Left e
  Right (e, ts1) ->
    case ts1 of
      TokSym "=" : r -> case parseExpr r of
        Left err -> Left err
        Right (v, r') -> Right (SAssign e v, r')
      TokSym op : r | op `elem` ["+=","-=","*=","/=","%="] ->
        case parseExpr r of
          Left err -> Left err
          Right (v, r') -> Right (SCompound (init op) e v, r')
      _ -> Right (SExpr e, ts1)

parseExpr :: P Expr
parseExpr = parseRange True

parseExprNoIs :: P Expr
parseExprNoIs = parseRange False

parseRange :: Bool -> P Expr
parseRange allowIs ts = case parsePipe allowIs ts of
  Left e -> Left e
  Right (l, ts1) ->
    case skipNLs ts1 of
      TokSym ".." : r -> case parsePipe allowIs r of
        Left e -> Left e
        Right (rr, r') -> Right (ERange l rr False, r')
      TokSym "..=" : r -> case parsePipe allowIs r of
        Left e -> Left e
        Right (rr, r') -> Right (ERange l rr True, r')
      _ -> Right (l, ts1)

parsePipe :: Bool -> P Expr
parsePipe allowIs ts = case parseBin allowIs 2 ts of
  Left e -> Left e
  Right (l, ts1) -> go l ts1
  where
    go l t1 = case skipNLs t1 of
      TokSym "|>" : r -> case parseBin allowIs 2 r of
        Left e -> Left e
        Right (rr, r') -> go (EPipe l rr) r'
      _ -> Right (l, t1)

binPrec :: Bool -> [Token] -> Maybe (String, Int, Int)
binPrec _ (TokSym "||" : _) = Just ("||", 2, 1)
binPrec _ (TokSym "&&" : _) = Just ("&&", 3, 1)
binPrec _ (TokSym "|" : _) = Just ("|", 4, 1)
binPrec _ (TokSym "^" : _) = Just ("^", 5, 1)
binPrec _ (TokSym "&" : _) = Just ("&", 6, 1)
binPrec _ (TokSym "==" : _) = Just ("==", 7, 1)
binPrec _ (TokSym "!=" : _) = Just ("!=", 7, 1)
binPrec _ (TokSym "<=" : _) = Just ("<=", 8, 1)
binPrec _ (TokSym ">=" : _) = Just (">=", 8, 1)
binPrec _ (TokSym "<" : _) = Just ("<", 8, 1)
binPrec _ (TokSym ">" : _) = Just (">", 8, 1)
binPrec _ (TokSym "<<" : _) = Just ("<<", 9, 1)
binPrec _ (TokSym ">>" : _) = Just (">>", 9, 1)
binPrec _ (TokSym "+" : _) = Just ("+", 10, 1)
binPrec _ (TokSym "-" : _) = Just ("-", 10, 1)
binPrec _ (TokSym "*" : _) = Just ("*", 11, 1)
binPrec _ (TokSym "/" : _) = Just ("/", 11, 1)
binPrec _ (TokSym "%" : _) = Just ("%", 11, 1)
binPrec allowIs (TokIdent "and" : _) = Just ("&&", 3, 1)
binPrec allowIs (TokIdent "or" : _) = Just ("||", 2, 1)
binPrec allowIs (TokIdent "eq" : _) = Just ("==", 7, 1)
binPrec allowIs (TokIdent "ne" : _) = Just ("!=", 7, 1)
binPrec True (TokIdent "is" : _) = Just ("==", 7, 1)
binPrec _ (TokIdent "in" : _) = Just ("in", 7, 1)
binPrec _ _ = Nothing

parseBin :: Bool -> Int -> P Expr
parseBin allowIs minPrec ts = case parseUnary allowIs ts of
  Left e -> Left e
  Right (l, ts1) -> go l ts1
  where
    go l t1 =
      let t2 = skipNLs t1
      in case t2 of
           TokIdent "as" : r | 7 >= minPrec -> case parseType r of
             Left e -> Left e
             Right (ty, r1) -> go (ECast l ty) r1
           _ -> case binPrec allowIs t2 of
                  Just (op, prec, oplen) | prec >= minPrec ->
                    let r = drop oplen t2
                    in case parseBin allowIs (prec + 1) r of
                         Left e -> Left e
                         Right (rr, r') -> go (EBinOp op l rr) r'
                  _ -> Right (l, t1)
    appendCommaHack _ r = r

parseUnary :: Bool -> P Expr
parseUnary allowIs ts =
  case skipNLs ts of
    TokSym "-" : r -> case parseUnary allowIs r of
      Left e -> Left e
      Right (e, r') -> Right (EUnary "-" e, r')
    TokSym "!" : r -> case parseUnary allowIs r of
      Left e -> Left e
      Right (e, r') -> Right (EUnary "!" e, r')
    TokSym "~" : r -> case parseUnary allowIs r of
      Left e -> Left e
      Right (e, r') -> Right (EUnary "~" e, r')
    TokIdent "not" : r -> case parseUnary allowIs r of
      Left e -> Left e
      Right (e, r') -> Right (EUnary "!" e, r')
    _ -> parsePostfix allowIs ts

parsePostfix :: Bool -> P Expr
parsePostfix allowIs ts = case parsePrimary allowIs ts of
  Left e -> Left e
  Right (e, ts1) -> go e ts1
  where
    go e t1 =
      -- Postfix operators (), [] and record literals must be on the same
      -- line (a following line may start a new statement, e.g. a list
      -- literal); only '.' may continue a method chain across lines.
      case t1 of
        TokSym "(" : r -> case parseArgs r of
          Left err -> Left err
          Right (args, r') -> go (ECall e args) r'
        TokSym "[" : r -> case parseExpr r of
          Left err -> Left err
          Right (idx, r1) -> case expectSym "]" r1 of
            Left err -> Left err
            Right (_, r2) -> go (EIndex e idx) r2
        TokSym "{" : r | isRecordStart e && recordLook r -> case parseRecordLit e r of
          Left err -> Left err
          Right (lit, r') -> go lit r'
        _ -> case skipNLs t1 of
          TokSym "." : TokIdent name : r ->
            case skipNLs r of
              TokSym "(" : r1 -> case parseArgs r1 of
                Left err -> Left err
                Right (args, r2) -> go (if isCtorName e name then ECall (EField e name) args else EMethod e name args) r2
              _ -> go (EField e name) r
          TokSym "?." : TokIdent name : r -> go (EField e name) r
          _ -> Right (e, t1)
    isRecordStart (EVar n) = case n of { (c:_) -> isUpper c; [] -> False }
    isRecordStart _ = False
    isCtorName (EVar n) m = up n && up m
      where up (c:_) = isUpper c
            up [] = False
    isCtorName _ _ = False
    recordLook r =
      case skipNLs r of
        TokSym "}" : _ -> True
        TokIdent _ : TokSym ":" : _ -> True
        _ -> False

parseRecordLit :: Expr -> P Expr
parseRecordLit (EVar name) ts = go [] ts
  where
    go acc t =
      let t0 = dropWhile (\x -> isSep x || x == TokSym ",") t
      in case t0 of
           TokSym "}" : r -> Right (ERecordLit name (reverse acc), r)
           TokIdent fname : r ->
             case skipNLs r of
               TokSym ":" : r1 -> case parseExpr r1 of
                 Left e -> Left e
                 Right (v, r2) -> go ((fname, v) : acc) r2
               other -> Left (errAt "expected ':' in record literal" (case other of {(x:_) -> x; [] -> TokEOF}))
           x : _ -> Left (errAt "expected field in record literal" x)
           [] -> Left "unterminated record literal"
parseRecordLit _ _ = Left "record literal needs a type name"

parseArgs :: P [Expr]
parseArgs ts =
  let t0 = skipNLs ts
  in if atSym ")" t0
       then case t0 of
              TokSym ")" : r -> Right ([], r)
              _ -> Right ([], t0)
       else go t0
  where
    go t = case parseExpr t of
      Left e -> Left e
      Right (a, r1) ->
        case skipNLs r1 of
          TokSym "," : r2 -> case go r2 of
            Left e -> Left e
            Right (rest, r3) -> Right (a : rest, r3)
          TokSym ")" : r2 -> Right ([a], r2)
          other -> Left (errAt "expected ',' or ')' in arguments" (case other of {(x:_) -> x; [] -> TokEOF}))

parsePrimary :: Bool -> P Expr
parsePrimary allowIs ts =
  case skipNLs ts of
    TokInt n : r -> Right (EInt n, r)
    TokFloat f : r -> Right (EFloat f, r)
    TokString s : r -> case expandInterp s of
      Left e -> Left e
      Right e -> Right (e, r)
    TokChar c : r -> Right (EChar c, r)
    TokIdent "true" : r -> Right (EBool True, r)
    TokIdent "false" : r -> Right (EBool False, r)
    TokIdent "if" : r -> parseIf r
    TokIdent "when" : r -> parseWhen r
    TokIdent "match" : r -> parseWhen r
    TokIdent name : TokSym "->" : r -> case parseExpr r of
      Left e -> Left e
      Right (body, r') -> Right (ELambda [name] body, r')
    TokIdent name : r -> Right (EVar name, r)
    TokSym "(" : r ->
      case tryLambda (TokSym "(" : r) of
        Just (params, r1) -> case parseExpr r1 of
          Left e -> Left e
          Right (body, r2) -> Right (ELambda params body, r2)
        Nothing -> parseParen r
    TokSym "[" : r -> parseListLit r
    TokSym "{" : _ -> case parseBlockStmts (skipNLs ts) of
      Left e -> Left e
      Right (stmts, r) -> Right (EBlock stmts, r)
    TokSym "-" : r -> case parsePostfix allowIs r of
      Left e -> Left e
      Right (e, r') -> Right (EUnary "-" e, r')
    t : _ -> Left (errAt "expected expression" t)
    [] -> Left "unexpected end of input in expression"
  where
    parseParen r =
      let r0 = skipNLs r
      in if atSym ")" r0
           then case r0 of { TokSym ")" : r1 -> Right (EUnit, r1); _ -> Right (EUnit, r0) }
           else case goExprs r0 of
                  Left e -> Left e
                  Right (es, r1) -> Right (case es of { [x] -> x; _ -> ETuple es }, r1)
    goExprs t = case parseExpr t of
      Left e -> Left e
      Right (a, r1) ->
        case skipNLs r1 of
          TokSym "," : r2 -> case goExprs r2 of
            Left e -> Left e
            Right (rest, r3) -> Right (a : rest, r3)
          TokSym ")" : r2 -> Right ([a], r2)
          other -> Left (errAt "expected ',' or ')'" (case other of {(x:_) -> x; [] -> TokEOF}))
    parseListLit r =
      let r0 = skipNLs r
      in if atSym "]" r0
           then case r0 of { TokSym "]" : r1 -> Right (EList [], r1); _ -> Right (EList [], r0) }
           else case go r0 of
                  Left e -> Left e
                  Right (es, r1) -> Right (EList es, r1)
      where
        go t = case parseExpr t of
          Left e -> Left e
          Right (a, r1) ->
            case skipNLs r1 of
              TokSym "," : r2 -> case go r2 of
                Left e -> Left e
                Right (rest, r3) -> Right (a : rest, r3)
              TokSym "]" : r2 -> Right ([a], r2)
              other -> Left (errAt "expected ',' or ']' in list literal" (case other of {(x:_) -> x; [] -> TokEOF}))
    tryLambda t0 =
      case t0 of
        TokSym "(" : r -> trialParams r
        _ -> Nothing
      where
        trialParams t =
          let t1 = skipNLs t
          in case t1 of
               TokSym ")" : r -> case skipNLs r of
                 TokSym "->" : r2 -> Just ([], r2)
                 _ -> Nothing
               TokIdent n : r -> trialRest [n] r
               _ -> Nothing
        trialRest acc t =
          let t1 = skipNLs t
          in case t1 of
               TokSym ":" : r -> case parseType r of
                 Right (_, r2) -> trialRest acc r2
                 Left _ -> Nothing
               TokSym "," : r -> case skipNLs r of
                 TokIdent n : r2 -> trialRest (acc ++ [n]) r2
                 _ -> Nothing
               TokSym ")" : r -> case skipNLs r of
                 TokSym "->" : r2 -> Just (acc, r2)
                 _ -> Nothing
               _ -> Nothing

parseIf :: P Expr
parseIf ts = case parseExpr ts of
  Left e -> Left e
  Right (cond, ts1) -> case parseBlockStmts ts1 of
    Left e -> Left e
    Right (thenStmts, ts2) ->
      let thenE = EBlock thenStmts
      in case skipNLs ts2 of
           TokIdent "else" : r ->
             case skipNLs r of
               TokIdent "if" : r2 -> case parseIf r2 of
                 Left e -> Left e
                 Right (elseE, r3) -> Right (EIf cond thenE elseE, r3)
               _ -> case parseBlockStmts r of
                 Left e -> Left e
                 Right (elseStmts, r3) -> Right (EIf cond thenE (EBlock elseStmts), r3)
           _ -> Right (EIf cond thenE EUnit, ts2)

parseWhen :: P Expr
parseWhen ts = case parseExprNoIs ts of
  Left e -> Left e
  Right (scrut, ts1) ->
    case skipNLs ts1 of
      TokIdent "is" : r ->
        case skipNLs r of
          TokSym "{" : _ -> case parseArms r of
            Left e -> Left e
            Right (arms, r') -> Right (EWhen scrut arms, r')
          _ -> case parsePattern r of
            Left e -> Left e
            Right (pat, r1) ->
              case skipNLs r1 of
                TokIdent "then" : r2 -> case parseExpr r2 of
                  Left e -> Left e
                  Right (body, r3) ->
                    case skipNLs r3 of
                      TokIdent "else" : r4 -> case parseExpr r4 of
                        Left e -> Left e
                        Right (e2, r5) -> Right (EWhen scrut [(pat, body), (PWildcard, e2)], r5)
                      _ -> Right (EWhen scrut [(pat, body)], r3)
                t : _ -> Left (errAt "expected 'then' in when expression" t)
                [] -> Left "unexpected end in when expression"
      TokSym "{" : _ ->
        -- Arms without `is` (match style), or an if-like when block.
        case parseArms ts1 of
          Right (arms, r') -> Right (EWhen scrut arms, r')
          Left _ -> case parseBlockStmts ts1 of
            Left e -> Left e
            Right (thenStmts, ts2) ->
              case skipNLs ts2 of
                TokIdent "else" : r -> case parseBlockStmts r of
                  Left e -> Left e
                  Right (elseStmts, r3) -> Right (EIf scrut (EBlock thenStmts) (EBlock elseStmts), r3)
                _ -> Right (EIf scrut (EBlock thenStmts) EUnit, ts2)
      t : _ -> Left (errAt "expected 'is' or '{' in when expression" t)
      [] -> Left "unexpected end in when expression"

parseArms :: P [(Pattern, Expr)]
parseArms ts = do
  (_, ts1) <- expectSym "{" ts
  go ts1
  where
    go t =
      let t0 = dropWhile (\x -> isSep x || x == TokSym ",") t
      in case t0 of
           TokSym "}" : r -> Right ([], r)
           _ -> case parsePattern t0 of
                  Left e -> Left e
                  Right (pat, r1) ->
                    case skipNLs r1 of
                      TokSym "=>" : r2 -> do
                        (body, r3) <- parseArmBody r2
                        let r4 = case r3 of { TokSym "," : rr -> rr; _ -> r3 }
                        case go r4 of
                          Left e -> Left e
                          Right (rest, r5) -> Right ((pat, body) : rest, r5)
                      other -> Left (errAt "expected '=>' in when arm" (case other of {(x:_) -> x; [] -> TokEOF}))
    parseArmBody t =
      case skipNLs t of
        TokSym "{" : _ -> case parseBlockStmts t of
          Left e -> Left e
          Right (stmts, r) -> Right (EBlock stmts, r)
        _ -> parseExpr t

parsePattern :: P Pattern
parsePattern ts = case parsePatternPrim ts of
  Left e -> Left e
  Right (p, ts1) ->
    let ts2 = skipNLs ts1
    in case ts2 of
         TokSym "|" : r -> case parsePattern r of
           Left e -> Left e
           Right (p2, r') ->
             let alts = [p] ++ (case p2 of { POr ps -> ps; _ -> [p2] })
             in Right (POr alts, r')
         _ -> Right (p, ts1)

parsePatternPrim :: P Pattern
parsePatternPrim ts =
  case skipNLs ts of
    TokIdent "_" : r -> Right (PWildcard, r)
    TokInt n : r -> Right (PLitInt n, r)
    TokFloat f : r -> Right (PLitFloat f, r)
    TokString s : r -> Right (PLitString s, r)
    TokChar c : r -> Right (PLitChar c, r)
    TokIdent "true" : r -> Right (PLitBool True, r)
    TokIdent "false" : r -> Right (PLitBool False, r)
    TokSym "-" : TokInt n : r -> Right (PLitInt (negate n), r)
    TokSym "(" : r -> goParen r
    TokSym "[" : r -> goListPat r
    TokIdent name1 : TokSym "." : TokIdent name2 : r ->
      case skipNLs r of
        TokSym "(" : r1 -> case parsePatArgs r1 of
          Left e -> Left e
          Right (ps, r2) -> Right (PConstructor name1 name2 ps, r2)
        _ -> Right (PConstructor name1 name2 [], r)
    TokIdent name : r
      | name == "_" -> Right (PWildcard, r)
      | case name of { (c:_) -> isUpper c; [] -> False } ->
          case skipNLs r of
            TokSym "(" : r1 -> case parsePatArgs r1 of
              Left e -> Left e
              Right (ps, r2) -> Right (PConstructor "" name ps, r2)
            _ -> Right (PConstructor "" name [], r)
      | otherwise -> Right (PVar name, r)
    t : _ -> Left (errAt "expected pattern" t)
    [] -> Left "unexpected end in pattern"
  where
    goParen r =
      let r0 = skipNLs r
      in if atSym ")" r0
           then case r0 of { TokSym ")" : r1 -> Right (PTuple [], r1); _ -> Right (PTuple [], r0) }
           else case goPats r0 of
                  Left e -> Left e
                  Right (ps, r1) -> Right (case ps of { [x] -> x; _ -> PTuple ps }, r1)
    goListPat r =
      let r0 = skipNLs r
      in if atSym "]" r0
           then case r0 of { TokSym "]" : r1 -> Right (PListPattern [], r1); _ -> Right (PListPattern [], r0) }
           else case goPatsList r0 of
                  Left e -> Left e
                  Right (ps, r1) -> Right (PListPattern ps, r1)
    goPats t = case parsePattern t of
      Left e -> Left e
      Right (p, r1) -> case skipNLs r1 of
        TokSym "," : r2 -> case goPats r2 of
          Left e -> Left e
          Right (rest, r3) -> Right (p : rest, r3)
        TokSym ")" : r2 -> Right ([p], r2)
        other -> Left (errAt "expected ',' or ')' in pattern" (case other of {(x:_) -> x; [] -> TokEOF}))
    goPatsList t = case parsePattern t of
      Left e -> Left e
      Right (p, r1) -> case skipNLs r1 of
        TokSym "," : r2 -> case goPatsList r2 of
          Left e -> Left e
          Right (rest, r3) -> Right (p : rest, r3)
        TokSym "]" : r2 -> Right ([p], r2)
        other -> Left (errAt "expected ',' or ']' in pattern" (case other of {(x:_) -> x; [] -> TokEOF}))

parsePatArgs :: P [Pattern]
parsePatArgs ts =
  let t0 = skipNLs ts
  in if atSym ")" t0
       then case t0 of { TokSym ")" : r -> Right ([], r); _ -> Right ([], t0) }
       else go t0
  where
    go t = case parsePattern t of
      Left e -> Left e
      Right (p, r1) -> case skipNLs r1 of
        TokSym "," : r2 -> case go r2 of
          Left e -> Left e
          Right (rest, r3) -> Right (p : rest, r3)
        TokSym ")" : r2 -> Right ([p], r2)
        other -> Left (errAt "expected ',' or ')' in constructor pattern" (case other of {(x:_) -> x; [] -> TokEOF}))

expandInterp :: String -> Either String Expr
expandInterp s = build (segments s)
  where
    build segs =
      let exprs = [ segExpr seg | seg <- segs, not (isEmptyStr seg) ]
      in case exprs of
           [] -> Right (EString "")
           [x] -> Right x
           (x : xs) -> Right (foldl (\a b -> EBinOp "+" a b) x xs)
    isEmptyStr (SLit "") = True
    isEmptyStr _ = False
    segExpr (SLit t) = EString t
    segExpr (SVar n) = EVar n
    segExpr (SExprStr t) = case tokenize t of
      Left e -> EString ("${" ++ e ++ "}")
      Right toks -> case parseExpr toks of
        Right (e, _) -> e
        Left _ -> EString ("${" ++ t ++ "}")
    segments [] = [SLit ""]
    segments str = goSegs str
    goSegs [] = [SLit ""]
    goSegs ('$' : '{' : rest) =
      let (inner, rest') = balanced 1 rest []
      in SExprStr inner : goSegs rest'
    goSegs ('$' : rest) =
      let (name, rest') = span (\c -> c /= ' ' && c /= '\t' && c /= '\n' && c /= '"' && c /= '$' && c /= '.' && c /= ',' && c /= '}' && c /= ')' && c /= ':' && c /= ';') rest
      in if null name then SLit "$" : goSegs rest
         else SVar name : goSegs rest'
    goSegs str =
      let (lit, rest') = spanLit str
      in SLit lit : (if null rest' then [] else goSegs rest')
    spanLit str = span (\c -> c /= '$') str
    balanced 0 rest acc = (reverse acc, rest)
    balanced _ [] acc = (reverse acc, [])
    balanced n ('{' : r) acc = balanced (n + 1) r ('{' : acc)
    balanced n ('}' : r) acc = balanced (n - 1) r ('}' : acc)
    balanced n (c : r) acc = balanced n r (c : acc)

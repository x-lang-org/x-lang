-- | C code generation for the Haskell X compiler.
--
-- Generated C links against runtime/xrt.c (strings, arrays, I/O and a
-- regex engine).  Expressions are generated together with a list of
-- prelude statements that must run before the enclosing statement; this
-- keeps every generated expression a pure C expression while letting the
-- source use blocks, `when` expressions and list literals anywhere.
module CodegenC (generateC) where

import Ast
import TypeCheck
import Data.Char (isAlphaNum, isUpper)
import Data.List (nub, intercalate, findIndex, elemIndex, partition)

-- * Tiny State monad (base only; avoids an mtl dependency)

newtype CG a = CG { runCG :: CGState -> (a, CGState) }

data CGState = CGState
  { cgCounter :: Int
  , cgCtx :: Ctx
  , cgRet :: XType
  , cgInMain :: Bool
  }

instance Functor CG where
  fmap f (CG g) = CG (\s -> let (a, s') = g s in (f a, s'))

instance Applicative CG where
  pure a = CG (\s -> (a, s))
  CG f <*> CG g = CG (\s -> let (h, s1) = f s; (a, s2) = g s1 in (h a, s2))

instance Monad CG where
  CG g >>= f = CG (\s -> let (a, s1) = g s in runCG (f a) s1)

getCtx :: CG Ctx
getCtx = CG (\s -> (cgCtx s, s))

fresh :: String -> CG String
fresh pfx = CG (\s -> (pfx ++ show (cgCounter s), s { cgCounter = cgCounter s + 1 }))

withRet :: XType -> Bool -> CG a -> CG a
withRet rt inMain (CG g) = CG (\s -> g s { cgRet = rt, cgInMain = inMain })

type Env = [(String, XType)]

-- * Names and C types

cname :: String -> String
cname n = "xv_" ++ concatMap enc n
  where
    enc c | (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_' = [c]
          | otherwise = "_u" ++ show (fromEnum c) ++ "_"

sanitize :: String -> String
sanitize n = concatMap enc n
  where
    enc c | (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_' = [c]
          | otherwise = "_u" ++ show (fromEnum c) ++ "_"

fnName :: String -> String
fnName n = "xfn_" ++ sanitize n

ctype :: Ctx -> XType -> String
ctype _ TInt = "long long"
ctype _ TFloat = "double"
ctype _ TBool = "int"
ctype _ TChar = "long long"
ctype _ TString = "XString *"
ctype _ TUnit = "int"
ctype _ (TArray _) = "XArray *"
ctype _ (TFixedArray _ _) = "XArray *"
ctype ctx (TNamed n)
  | n `elem` map fst (ctxRecords ctx) = "struct XRec_" ++ sanitize n ++ " *"
  | n `elem` map fst (ctxEnums ctx) = "struct XEnum_" ++ sanitize n ++ " *"
  | otherwise = "long long"
ctype _ (TGeneric _ _) = "long long"
ctype _ (TTuple _) = "long long"
ctype _ TUnknown = "long long"

zeroFor :: Ctx -> XType -> String
zeroFor ctx t =
  case t of
    TFloat -> "0.0"
    TString -> "xstr_new(\"\")"
    TArray et -> "x_array_new(sizeof(" ++ ctype ctx et ++ "))"
    TFixedArray et _ -> "x_array_new(sizeof(" ++ ctype ctx et ++ "))"
    TNamed _ -> "NULL"
    TGeneric _ _ -> "0"
    TTuple _ -> "0"
    _ -> "0"
  where
    _unused = ctx

-- NOTE: the TFixedArray case above is never used with the stray token;
-- see zeroFor' below (kept simple to avoid a second pattern).

isUnitExpr :: Expr -> Bool
isUnitExpr EUnit = True
isUnitExpr _ = False

adj :: XType -> XType -> String -> String
adj target source e
  | target == source = e
  | target == TFloat && source `elem` [TInt, TBool, TChar] = "(double)(" ++ e ++ ")"
  | target == TInt && source == TFloat = "(long long)(" ++ e ++ ")"
  | target == TInt && source == TBool = e
  | target == TBool && source `elem` [TInt, TFloat, TChar] = "(" ++ e ++ ")"
  | target == TString && source /= TString =
      case source of
        TFloat -> "xstr_concat_float(xstr_new(\"\"), " ++ e ++ ")"
        TBool -> "xstr_concat_bool(xstr_new(\"\"), " ++ e ++ ")"
        TChar -> "xstr_concat_char(xstr_new(\"\"), " ++ e ++ ")"
        _ -> "xstr_concat_int(xstr_new(\"\"), " ++ e ++ ")"
  | target == TInt && source == TString = "x_parse_int(" ++ e ++ ")"
  | target == TFloat && source == TString = "x_parse_float(" ++ e ++ ")"
  | target == TChar && source `elem` [TInt, TString] = e
  | otherwise = e

promote :: XType -> XType -> XType
promote TFloat _ = TFloat
promote _ TFloat = TFloat
promote TInt _ = TInt
promote _ TInt = TInt
promote a _ = a

-- * Entry point

generateC :: String -> Program -> String
generateC runtime (Program decls) =
  let ctx = buildCtx (Program decls)
      st0 = CGState 0 ctx TUnit False
      (body, _) = runCG (genProgram decls) st0
  in body
  where
    genProgram ds = do
      let ctx' = buildCtx (Program ds)
          records = ctxRecords ctx'
          enums = ctxEnums ctx'
          fnDecls = [ d | d@(DFunction {}) <- ds ]
          topStmts = [ s | DStmt s <- ds, not (isDummy s) ]
          -- Top-level `let`/`constant` bindings become C globals (initialised
          -- at the start of main, in source order) so functions can use them.
          (globalLets, otherStmts) = partition isConst topStmts
          globalTypes = globalTypeList ctx' globalLets
          globalDecls = [ "static " ++ ctype ctx' t ++ " " ++ cname n ++ ";" | (n, t) <- globalTypes ]
          hasMainFn = any (\n -> n == "main") [ n | DFunction n _ _ _ <- ds ]
      parts1 <- mapM genRecordStruct records
      parts2 <- mapM genEnumStruct enums
      let protos = [ protoLine ctx' d | d <- fnDecls ]
      fnBodies <- mapM (genFunction' ctx') fnDecls
      (initLines, globalEnv) <- genGlobalInits ctx' globalLets
      mainBody <- if hasMainFn
                    then return (["int main(int argc, char **argv) { x_set_args(argc, argv);"] ++ initLines ++ ["(void)xfn_main(); return 0;", "}"])
                    else do
                      (lines, _) <- withRet TInt True (genStmtList ctx' globalEnv otherStmts)
                      return (["int main(int argc, char **argv) { x_set_args(argc, argv);"] ++ initLines ++ lines ++ ["return 0;", "}"])
      return (intercalate "\n"
        ([ "#include <stdio.h>", "#include <stdlib.h>", "#include <string.h>", "#include <math.h>", "" ]
         ++ [runtime, ""]
         ++ parts1 ++ parts2 ++ globalDecls ++ protos ++ fnBodies ++ mainBody ++ [""]))
    isConst (SConst {}) = True
    isConst _ = False
    globalTypeList ctx' lets = go [] lets
      where
        go _ [] = []
        go env (SLet _ n ann v : rest) =
          let t = case ann of { Just a -> a; Nothing -> let t0 = inferExpr ctx' env v in if t0 == TUnknown then TInt else t0 }
          in (n, t) : go ((n, t) : env) rest
        go env (SConst n ann v : rest) =
          let t = case ann of { Just a -> a; Nothing -> let t0 = inferExpr ctx' env v in if t0 == TUnknown then TInt else t0 }
          in (n, t) : go ((n, t) : env) rest
        go env (_ : rest) = go env rest
    genGlobalInits ctx' lets = genGlobalInitsWith ctx' [] lets
    genGlobalInitsWith _ env [] = return ([], env)
    genGlobalInitsWith ctx' env (SLet _ n ann v : rest) = do
      let t = case ann of { Just a -> a; Nothing -> let t0 = inferExpr ctx' env v in if t0 == TUnknown then TInt else t0 }
          vt = inferExpr ctx' env v
      (pre, ve) <- genExpr ctx' env v
      (lines2, env2) <- genGlobalInitsWith ctx' ((n, t) : env) rest
      return (pre ++ [cname n ++ " = " ++ adj t vt ve ++ ";"] ++ lines2, env2)
    genGlobalInitsWith ctx' env (SConst n ann v : rest) = do
      let t = case ann of { Just a -> a; Nothing -> let t0 = inferExpr ctx' env v in if t0 == TUnknown then TInt else t0 }
          vt = inferExpr ctx' env v
      (pre, ve) <- genExpr ctx' env v
      (lines2, env2) <- genGlobalInitsWith ctx' ((n, t) : env) rest
      return (pre ++ [cname n ++ " = " ++ adj t vt ve ++ ";"] ++ lines2, env2)
    genGlobalInitsWith ctx' env (_ : rest) = genGlobalInitsWith ctx' env rest
    isDummy (SExpr EUnit) = True
    isDummy _ = False
    protoLine ctx' (DFunction n ps rt _) =
      let (pts, r) = case lookup n (ctxSigs ctx') of
                       Just s -> s
                       Nothing -> (map (\(_, a) -> maybe TUnknown id a) ps, maybe TUnknown id rt)
          rty = case r of { TUnit -> "void"; t -> ctype ctx' t }
          args = intercalate ", " [ ctype ctx' (paramType ps pts i) ++ " a" ++ show i | i <- [0 .. length ps - 1] ]
      in "static " ++ rty ++ " " ++ fnName n ++ "(" ++ (if null ps then "void" else args) ++ ");"
    protoLine _ _ = ""
    paramType ps pts i =
      case pts of
        [] -> case ps of { ((_, Just t) : _) -> t; _ -> TUnknown }
        (t : _) | i == 0 -> if t == TUnknown then unknownParam ps i else t
                | otherwise -> case (ps, pts) of
                    (_ : ps', _ : pts') -> paramType ps' pts' (i - 1)
                    _ -> TUnknown
      where
        unknownParam ((_, Just t) : _) _ = t
        unknownParam _ _ = TUnknown

genRecordStruct :: (String, [(String, XType)]) -> CG String
genRecordStruct (name, fields) = do
  ctx <- getCtx
  let sname = "XRec_" ++ sanitize name
      fieldLine (fname, ft) = "  " ++ ctype ctx ft ++ " xf_" ++ sanitize fname ++ ";"
      params = intercalate ", " [ ctype ctx ft ++ " a" ++ show i | i <- [0 .. length fields - 1], let (_, ft) = fields !! i ]
      assigns = [ "r->xf_" ++ sanitize fname ++ " = a" ++ show i ++ ";" | (i, (fname, _)) <- zip [0..] fields ]
      paramSig = if null fields then "void" else params
  return (unlines
    [ "typedef struct " ++ sname ++ " {"
    , intercalate "\n" (map fieldLine fields)
    , "} " ++ sname ++ ";"
    , "static struct " ++ sname ++ " *xmk_" ++ sanitize name ++ "(" ++ paramSig ++ ") {"
    , "  struct " ++ sname ++ " *r = (struct " ++ sname ++ " *)xmalloc(sizeof(struct " ++ sname ++ "));"
    , intercalate "\n" (map ("  " ++) assigns)
    , "  return r;"
    , "}"
    ])

genEnumStruct :: (String, [(String, [XType])]) -> CG String
genEnumStruct (name, variants) = do
  ctx <- getCtx
  let sname = "XEnum_" ++ sanitize name
      flatFields = [ ("f" ++ show i ++ "_" ++ show j, ft)
                   | (i, (_, fts)) <- zip [0..] variants, (j, ft) <- zip [0..] fts ]
      fieldLine (fn_, ft) = "  " ++ ctype ctx ft ++ " " ++ fn_ ++ ";"
      ctorLines (i, (vname, fts)) =
        let params = intercalate ", " [ ctype ctx ft ++ " a" ++ show j | (j, ft) <- zip [0..] fts ]
            sig = if null fts then "void" else params
            assigns = [ "r->" ++ ("f" ++ show i ++ "_" ++ show j) ++ " = a" ++ show j ++ ";" | j <- [0 .. length fts - 1] ]
        in unlines
             [ "static struct " ++ sname ++ " *xmk_" ++ sanitize name ++ "_" ++ sanitize vname ++ "(" ++ sig ++ ") {"
             , "  struct " ++ sname ++ " *r = (struct " ++ sname ++ " *)xmalloc(sizeof(struct " ++ sname ++ "));"
             , "  r->tag = " ++ show i ++ ";"
             , intercalate "\n" (map ("  " ++) assigns)
             , "  return r;"
             , "}"
             ]
  return (unlines
    ([ "typedef struct " ++ sname ++ " {"
     , "  int tag;"
     ] ++ map fieldLine flatFields ++
     [ "} " ++ sname ++ ";"
     ]) ++ concatMap ctorLines (zip [0..] variants))

sigOf :: Ctx -> String -> ([XType], XType)
sigOf ctx n =
  case lookup n (ctxSigs ctx) of
    Just s -> s
    Nothing -> ([], TUnknown)

paramTypesFor :: Ctx -> String -> [Param] -> [XType]
paramTypesFor ctx n ps =
  let (pts, _) = sigOf ctx n
      fromSig i = case drop i pts of { (t : _) | t /= TUnknown -> Just t; _ -> Nothing }
      fromAnn i = case drop i ps of { ((_, Just t) : _) -> Just t; _ -> Nothing }
      pick i = case (fromSig i, fromAnn i) of
                 (Just t, _) -> t
                 (_, Just t) -> t
                 _ -> TUnknown
  in [ pick i | i <- [0 .. length ps - 1] ]

genFunction :: Ctx -> Decl -> CG String
genFunction _ (DFunction {}) = return "" -- replaced below (kept for structure)
genFunction _ _ = return ""

-- The real function generator (separate to keep the recursion simple).
genFunction' :: Ctx -> Decl -> CG String
genFunction' ctx (DFunction name ps rtAnn body) = do
  let pts = paramTypesFor ctx name ps
      (_, rt0) = sigOf ctx name
      rt = if rt0 /= TUnknown then rt0 else maybe TUnknown id rtAnn
      env0 = zip (map fst ps) pts
      rty = if rt == TUnit then "void" else ctype ctx rt
      paramsC = if null ps then "void"
                else intercalate ", " [ ctype ctx t ++ " " ++ cname n | ((n, _), t) <- zip ps pts ]
  withRet rt False $ do
    (lines, _) <- case body of
      Right e -> do
        (pre, ex) <- genExpr ctx env0 e
        let et = inferExpr ctx env0 e
        return (pre ++ [ if rt == TUnit then "(void)(" ++ ex ++ ");"
                         else "return " ++ adj rt (effectiveType rt et) ex ++ ";" ], env0)
      Left stmts -> genFunctionBody ctx env0 stmts rt
    return (unlines
      ([ "static " ++ rty ++ " " ++ fnName name ++ "(" ++ paramsC ++ ") {" ]
       ++ lines ++ ["}", ""]))
genFunction' _ _ = return ""

effectiveType :: XType -> XType -> XType
effectiveType TUnknown t = t
effectiveType _ t = t

genFunctionBody :: Ctx -> Env -> [Stmt] -> XType -> CG ([String], Env)
genFunctionBody ctx env stmts rt = go env stmts
  where
    go e [] = return (if rt == TUnit then [] else ["return " ++ zeroFor ctx rt ++ ";"], e)
    go e [SExpr ex] = do
      (pre, evex) <- genExpr ctx e ex
      let et = inferExpr ctx e ex
      return (pre ++ [ if rt == TUnit then "(void)(" ++ evex ++ ");"
                       else "return " ++ adj rt et evex ++ ";" ], e)
    go e (s : rest) = do
      (lines, e') <- genStmt ctx e s
      (lines2, e'') <- go e' rest
      return (lines ++ lines2, e'')

-- * Statements

genStmtList :: Ctx -> Env -> [Stmt] -> CG ([String], Env)
genStmtList ctx env [] = return ([], env)
genStmtList ctx env (s : rest) = do
  (l1, e1) <- genStmt ctx env s
  (l2, e2) <- genStmtList ctx e1 rest
  return (l1 ++ l2, e2)

genStmt :: Ctx -> Env -> Stmt -> CG ([String], Env)
genStmt ctx env stmt =
  case stmt of
    SConst name ann val -> genStmt ctx env (SLet False name ann val)
    SLet mut name ann val -> do
      let vt = inferExpr ctx env val
          t = case ann of { Just a -> a; Nothing -> if vt == TUnknown then TInt else vt }
      (pre, ve) <- genExpr ctx env val
      tmp <- fresh "xlet_"
      let decl = (if mut then "" else "") ++ ctype ctx t ++ " " ++ cname name ++ " = " ++ adj t vt ve ++ ";"
      _ <- return tmp
      return (pre ++ [decl], (name, t) : env)
    SAssign target val -> do
      let vt = inferExpr ctx env val
      (vpre, ve) <- genExpr ctx env val
      (tpre, tref, tt) <- genTarget ctx env target
      return (vpre ++ tpre ++ [tref ++ " = " ++ adj tt vt ve ++ ";"], env)
    SCompound op target val -> do
      let vt = inferExpr ctx env val
      (vpre, ve) <- genExpr ctx env val
      (tpre1, tref1, tt) <- genTarget ctx env target
      (tpre2, tref2, _) <- genTarget ctx env target
      let comb = tref1 ++ " " ++ op ++ "= " ++ adj tt vt ve
          line = if op == "%" then tref1 ++ " = " ++ tref2 ++ " % " ++ adj tt vt ve ++ ";"
                 else comb ++ ";"
      return (vpre ++ tpre1 ++ tpre2 ++ [line], env)
    SExpr e -> do
      (pre, ex) <- genExpr ctx env e
      let et = inferExpr ctx env e
      return (pre ++ [if et == TUnit then ex ++ ";" else "(void)(" ++ ex ++ ");"], env)
    SReturn e -> do
      st <- CG (\s -> (s, s))
      let rt = cgRet st
          inMain = cgInMain st
      (pre, ex) <- genExpr ctx env e
      let et = inferExpr ctx env e
          line
            | inMain = if et == TUnit && isUnitExpr e then "return 0;" else "return " ++ adj TInt et ex ++ ";"
            | rt == TUnit = "(void)(" ++ ex ++ "); return;"
            | otherwise = "return " ++ adj rt et ex ++ ";"
      -- For unit returns we emit two statements:
      let lines = if rt == TUnit && not inMain then pre ++ ["(void)(" ++ ex ++ ");", "return;"] else pre ++ [line]
      return (lines, env)
    SBreak -> return (["break;"], env)
    SContinue -> return (["continue;"], env)
    SWhile cond body -> do
      (pre, ce) <- genExpr ctx env cond
      (blines, _) <- genStmtList ctx env body
      return (pre ++ ["while (" ++ ce ++ ") {"] ++ blines ++ ["}"], env)
    SFor var iter body ->
      case iter of
        ERange a b incl -> do
          let at = inferExpr ctx env a
              bt = inferExpr ctx env b
              ct = promote at bt
          (apre, ae) <- genExpr ctx env a
          (bpre, be) <- genExpr ctx env b
          lim <- fresh "xlim_"
          (blines, _) <- genStmtList ctx ((var, ct) : env) body
          let condOp = if incl then "<=" else "<"
              head1 = ctype ctx ct ++ " " ++ cname var ++ " = " ++ adj ct at ae ++ ";"
              head2 = ctype ctx ct ++ " " ++ lim ++ " = " ++ adj ct bt be ++ ";"
              loopHead = "while (" ++ cname var ++ " " ++ condOp ++ " " ++ lim ++ ") {"
              incr = cname var ++ "++;"
          return (apre ++ bpre ++ [head1, head2, loopHead] ++ blines ++ [incr, "}"], env)
        _ -> do
          let it = inferExpr ctx env iter
              et = elemType it
              elt = if et == TUnknown then TInt else et
          (ipre, ie) <- genExpr ctx env iter
          idx <- fresh "xidx_"
          let lenExpr = case it of
                          TString -> ie ++ "->len"
                          _ -> ie ++ "->len"
          (blines, _) <- genStmtList ctx ((var, elt) : env) body
          let declVar = ctype ctx elt ++ " " ++ cname var ++ " = " ++ accessElem ctx elt it ie idx ++ ";"
          return (ipre ++ [ "for (long long " ++ idx ++ " = 0; " ++ idx ++ " < (long long)(" ++ lenExpr ++ "); " ++ idx ++ "++) {"
                          , declVar ] ++ blines ++ ["}"], env)
    SDefer e -> genStmt ctx env (SExpr e)

accessElem :: Ctx -> XType -> XType -> String -> String -> String
accessElem ctx elt it arrE idxE =
  case it of
    TString -> "x_byte_at(" ++ arrE ++ ", " ++ idxE ++ ")"
    _ -> "((" ++ ctype ctx elt ++ "*)" ++ arrE ++ "->data)[" ++ idxE ++ "]"

genTarget :: Ctx -> Env -> Expr -> CG ([String], String, XType)
genTarget ctx env target =
  case target of
    EVar n ->
      let t = case lookup n env of { Just tt -> tt; Nothing -> TUnknown }
      in return ([], cname n, t)
    EIndex a i -> do
      let at = inferExpr ctx env a
          et = elemType at
          elt = if et == TUnknown then inferExpr ctx env i else et
      (apre, ae) <- genExpr ctx env a
      (ipre, ie) <- genExpr ctx env i
      let ref = case at of
                  TString -> errorTargetHack ae ie
                  _ -> "((" ++ ctype ctx elt ++ "*)" ++ ae ++ "->data)[" ++ ie ++ "]"
      return (apre ++ ipre, ref, elt)
    EField a fname -> do
      (apre, ae) <- genExpr ctx env a
      let at = inferExpr ctx env a
          ft = fieldType ctx at fname
      return (apre, ae ++ "->xf_" ++ sanitize fname, ft)
    _ -> return ([], "/*bad-target*/0", TUnknown)
  where
    errorTargetHack ae ie = "/*string-index-assign*/" ++ ae ++ "->data[" ++ ie ++ "]"

fieldType :: Ctx -> XType -> String -> XType
fieldType ctx (TNamed rn) fname =
  case lookup rn (ctxRecords ctx) of
    Just fields -> maybe TUnknown id (lookup fname fields)
    Nothing -> TUnknown
fieldType _ _ _ = TUnknown

-- * Expressions: returns (prelude lines, C expression)

genExpr :: Ctx -> Env -> Expr -> CG ([String], String)
genExpr ctx env e =
  case e of
    EInt n -> return ([], show n ++ "LL")
    EFloat f -> return ([], floatLit f)
    EBool b -> return ([], if b then "1" else "0")
    EString s -> return ([], "xstr_new(\"" ++ cEscape s ++ "\")")
    EChar c -> return ([], show (fromEnum c) ++ "LL")
    EUnit -> return ([], "0")
    EVar n ->
      case enumVariantOf ctx n of
        Just (en, vn, fts) | null fts -> return ([], "xmk_" ++ sanitize en ++ "_" ++ sanitize vn ++ "()")
        _ -> return ([], cname n)
    EList elems -> genListLit ctx env elems
    ETuple (x : _) -> genExpr ctx env x
    ETuple [] -> return ([], "0")
    ERecordLit name fvs -> genRecordLit ctx env name fvs
    ECall f args -> genCall ctx env f args
    EMethod recv m args -> genMethod ctx env recv m args
    EIndex a i -> do
      let at = inferExpr ctx env a
          et = elemType at
          elt = if et == TUnknown then TInt else et
      (apre, ae) <- genExpr ctx env a
      (ipre, ie) <- genExpr ctx env i
      let ex = case at of
                 TString -> "x_byte_at(" ++ ae ++ ", " ++ ie ++ ")"
                 _ -> "((" ++ ctype ctx elt ++ "*)" ++ ae ++ "->data)[" ++ ie ++ "]"
      return (apre ++ ipre, ex)
    EField a fname ->
      case a of
        EVar en
          | Just (en', vn, fts) <- enumVariantOf ctx fname, en' == en, null fts ->
              return ([], "xmk_" ++ sanitize en ++ "_" ++ sanitize vn ++ "()")
        _ -> do
          let at = inferExpr ctx env a
              ft = fieldType ctx at fname
          (apre, ae) <- genExpr ctx env a
          let _ = ft
          return (apre, ae ++ "->xf_" ++ sanitize fname)
    EBinOp op a b -> genBinOp ctx env op a b
    EUnary op a -> do
      (pre, ae) <- genExpr ctx env a
      at <- return (inferExpr ctx env a)
      let ex = case op of
                 "!" -> "(!(" ++ ae ++ "))"
                 "~" -> "(~(" ++ ae ++ "))"
                 "-" -> if at == TFloat then "(-(" ++ ae ++ "))" else "(-(long long)(" ++ ae ++ "))"
                 _ -> ae
      return (pre, ex)
    EIf cond t el -> genIfExpr ctx env cond t el
    EWhen scrut arms -> genWhenExpr ctx env scrut arms
    EBlock stmts -> genBlockExpr ctx env stmts
    ERange a b incl -> genRangeArray ctx env a b incl
    ECast a t -> do
      (pre, ae) <- genExpr ctx env a
      let at = inferExpr ctx env a
      return (pre, adj t at ae)
    EPipe a f ->
      case f of
        ECall fn args -> genCall ctx env fn (a : args)
        EVar fn -> genCall ctx env (EVar fn) [a]
        _ -> genExpr ctx env f
    ELambda _ _ -> return (["/* unsupported lambda */"], "0")

floatLit :: Double -> String
floatLit f =
  let s = show f
  in if any (`elem` s) ['e', 'E'] then s
     else if '.' `elem` s then s
     else s ++ ".0"

cEscape :: String -> String
cEscape = concatMap esc
  where
    esc '"' = "\\\""
    esc '\\' = "\\\\"
    esc '\n' = "\\n"
    esc '\r' = "\\r"
    esc '\t' = "\\t"
    esc c | fromEnum c < 32 || fromEnum c > 126 = concatMap octByte (utf8Bytes c)
          | otherwise = [c]
    octByte b = "\\" ++ pad (showOct b)
    pad s = replicate (3 - length s) '0' ++ s
    showOct n = go n ""
      where go 0 acc = if null acc then "0" else acc
            go m acc = go (m `div` 8) (toEnum (48 + m `mod` 8) : acc)
    utf8Bytes c
      | n < 128 = [n]
      | n < 2048 = [192 + n `div` 64, 128 + n `mod` 64]
      | n < 65536 = [224 + n `div` 4096, 128 + (n `div` 64) `mod` 64, 128 + n `mod` 64]
      | otherwise = [240 + n `div` 262144, 128 + (n `div` 4096) `mod` 64, 128 + (n `div` 64) `mod` 64, 128 + n `mod` 64]
      where n = fromEnum c

genListLit :: Ctx -> Env -> [Expr] -> CG ([String], String)
genListLit ctx env elems = do
  let et = case elems of
             (x : _) -> let t = inferExpr ctx env x in if t == TUnknown then TInt else t
             [] -> TInt
  arr <- fresh "xarr_"
  let decl = "XArray *" ++ arr ++ " = x_array_new(sizeof(" ++ ctype ctx et ++ "));"
      arrayElemType TUnknown = TInt
      arrayElemType t = t
  let genElem (i, el) = do
        (pre, ee) <- genExpr ctx env el
        ev <- fresh ("xev" ++ show i ++ "_")
        let et2 = inferExpr ctx env el
        return (pre ++ [ctype ctx (arrayElemType et2) ++ " " ++ ev ++ " = " ++ adj (arrayElemType et2) et2 ee ++ ";",
                        "x_array_push(" ++ arr ++ ", &" ++ ev ++ ");"])
  elemLines <- mapM genElem (zip [0..] elems)
  return (decl : concat elemLines, arr)

genRecordLit :: Ctx -> Env -> String -> [(String, Expr)] -> CG ([String], String)
genRecordLit ctx env name fvs = do
  let fields = case lookup name (ctxRecords ctx) of
                 Just fs -> fs
                 Nothing -> [(fn_, inferExpr ctx env v) | (fn_, v) <- fvs]
      orderedVals = [ lookupValue fname | (fname, _) <- fields ]
      lookupValue fn_ =
        case lookup fn_ fvs of
          Just v -> v
          Nothing -> EInt 0
  (pre, argStrs) <- genArgs ctx env orderedVals
  let argTypes = map snd fields
      adjArgs = zipWith3 (\t v s -> adj t (inferExpr ctx env v) s) argTypes orderedVals argStrs
  return (pre, "xmk_" ++ sanitize name ++ "(" ++ intercalate ", " adjArgs ++ ")")

genArgs :: Ctx -> Env -> [Expr] -> CG ([String], [String])
genArgs _ _ [] = return ([], [])
genArgs ctx env (a : rest) = do
  (p1, s1) <- genExpr ctx env a
  (p2, ss) <- genArgs ctx env rest
  return (p1 ++ p2, s1 : ss)

genRangeArray :: Ctx -> Env -> Expr -> Expr -> Bool -> CG ([String], String)
genRangeArray ctx env a b incl = do
  (apre, ae) <- genExpr ctx env a
  (bpre, be) <- genExpr ctx env b
  arr <- fresh "xarr_"
  var <- fresh "xrv_"
  let condOp = if incl then "<=" else "<"
      lines = [ "XArray *" ++ arr ++ " = x_array_new(sizeof(long long));"
              , "for (long long " ++ var ++ " = " ++ ae ++ "; " ++ var ++ " " ++ condOp ++ " " ++ be ++ "; " ++ var ++ "++) {"
              , "  long long xev_tmp = " ++ var ++ ";"
              , "  x_array_push(" ++ arr ++ ", &xev_tmp);"
              , "}" ]
  return (apre ++ bpre ++ lines, arr)

genBinOp :: Ctx -> Env -> String -> Expr -> Expr -> CG ([String], String)
genBinOp ctx env op a b = do
  let ta = inferExpr ctx env a
      tb = inferExpr ctx env b
  (apre, ae) <- genExpr ctx env a
  (bpre, be) <- genExpr ctx env b
  let pre = apre ++ bpre
      wrap x = "(" ++ x ++ ")"
      numOp = adj (promote ta tb) ta ae ++ " " ++ op ++ " " ++ adj (promote ta tb) tb be
      strPlus
        | ta == TString && tb == TString = "xstr_concat2(" ++ ae ++ ", " ++ be ++ ")"
        | ta == TString = toStringOf tb ++ "(" ++ ae ++ ", " ++ be ++ ")"
        | tb == TString = "xstr_concat2(" ++ toStringOf ta ++ "(xstr_new(\"\"), " ++ ae ++ "), " ++ be ++ ")"
        | otherwise = ae
      toStringOf TInt = "xstr_concat_int"
      toStringOf TFloat = "xstr_concat_float"
      toStringOf TBool = "xstr_concat_bool"
      toStringOf TChar = "xstr_concat_char"
      toStringOf _ = "xstr_concat_int"
      ex = case op of
             "+" | ta == TString || tb == TString -> strPlus
             "+" -> wrap numOp
             "-" | ta == TFloat || tb == TFloat -> "(double)(" ++ ae ++ ") - (double)(" ++ be ++ ")"
                 | otherwise -> wrap numOp
             "*" | ta == TFloat || tb == TFloat -> "(double)(" ++ ae ++ ") * (double)(" ++ be ++ ")"
                 | otherwise -> wrap numOp
             "/" | ta == TFloat || tb == TFloat -> "((double)(" ++ ae ++ ") / (double)(" ++ be ++ "))"
                 | otherwise -> "((long long)(" ++ ae ++ ") / (long long)(" ++ be ++ "))"
             "%" -> "((long long)(" ++ ae ++ ") % (long long)(" ++ be ++ "))"
             "==" | ta == TString && tb == TString -> "x_string_equal(" ++ ae ++ ", " ++ be ++ ")"
                  | otherwise -> wrap (ae ++ " == " ++ be)
             "!=" | ta == TString && tb == TString -> "(!x_string_equal(" ++ ae ++ ", " ++ be ++ "))"
                  | otherwise -> wrap (ae ++ " != " ++ be)
             "<" | ta == TString && tb == TString -> "(x_string_cmp(" ++ ae ++ ", " ++ be ++ ") < 0)"
                 | otherwise -> wrap (ae ++ " < " ++ be)
             ">" | ta == TString && tb == TString -> "(x_string_cmp(" ++ ae ++ ", " ++ be ++ ") > 0)"
                 | otherwise -> wrap (ae ++ " > " ++ be)
             "<=" | ta == TString && tb == TString -> "(x_string_cmp(" ++ ae ++ ", " ++ be ++ ") <= 0)"
                  | otherwise -> wrap (ae ++ " <= " ++ be)
             ">=" | ta == TString && tb == TString -> "(x_string_cmp(" ++ ae ++ ", " ++ be ++ ") >= 0)"
                  | otherwise -> wrap (ae ++ " >= " ++ be)
             "&&" -> "((" ++ ae ++ ") && (" ++ be ++ "))"
             "||" -> "((" ++ ae ++ ") || (" ++ be ++ "))"
             "&" -> "((long long)(" ++ ae ++ ") & (long long)(" ++ be ++ "))"
             "|" -> "((long long)(" ++ ae ++ ") | (long long)(" ++ be ++ "))"
             "^" -> "((long long)(" ++ ae ++ ") ^ (long long)(" ++ be ++ "))"
             "<<" -> "((long long)(" ++ ae ++ ") << (long long)(" ++ be ++ "))"
             ">>" -> "((long long)(" ++ ae ++ ") >> (long long)(" ++ be ++ "))"
             "in" -> "0 /* unsupported 'in' */"
             _ -> wrap numOp
  return (pre, ex)

genIfExpr :: Ctx -> Env -> Expr -> Expr -> Expr -> CG ([String], String)
genIfExpr ctx env cond t el = do
  let rt0 = inferExpr ctx env (EIf cond t el)
      rt = if rt0 == TUnknown then TInt else rt0
  (cpre, ce) <- genExpr ctx env cond
  tmp <- fresh "xif_"
  let decl = ctype ctx rt ++ " " ++ tmp ++ " = " ++ zeroFor ctx rt ++ ";"
  thenLines <- genAssignValue ctx env tmp rt t
  elseLines <- genAssignValue ctx env tmp rt el
  return (cpre ++ [decl, "if (" ++ ce ++ ") {"] ++ thenLines ++ ["} else {"] ++ elseLines ++ ["}"], tmp)

genAssignValue :: Ctx -> Env -> String -> XType -> Expr -> CG [String]
genAssignValue ctx env tmp rt e =
  case e of
    EBlock stmts -> genValueBlock ctx env stmts tmp rt
    EUnit -> return (if rt == TUnit then [] else [tmp ++ " = " ++ zeroFor ctx rt ++ ";"])
    _ -> do
      (pre, ex) <- genExpr ctx env e
      let et = inferExpr ctx env e
      if rt == TUnit
        then return (pre ++ ["(void)(" ++ ex ++ ");"])
        else return (pre ++ [tmp ++ " = " ++ adj rt et ex ++ ";"])

genValueBlock :: Ctx -> Env -> [Stmt] -> String -> XType -> CG [String]
genValueBlock ctx env stmts tmp rt = go env stmts
  where
    go _ [] = return []
    go e [SExpr ex] = genAssignValue ctx e tmp rt ex
    go e (s : rest) = do
      (l1, e1) <- genStmt ctx e s
      l2 <- go e1 rest
      return (l1 ++ l2)

genBlockExpr :: Ctx -> Env -> [Stmt] -> CG ([String], String)
genBlockExpr ctx env stmts = do
  let rt0 = inferBlock ctx env stmts
      rt = if rt0 == TUnknown then TInt else rt0
  tmp <- fresh "xblk_"
  let decl = ctype ctx rt ++ " " ++ tmp ++ " = " ++ zeroFor ctx rt ++ ";"
  lines <- genValueBlock ctx env stmts tmp rt
  return ([decl, "{"] ++ lines ++ ["}"], tmp)

-- Pattern matching -------------------------------------------------------

patternInfo :: Ctx -> Env -> String -> XType -> Pattern -> (String, [(String, String, XType)])
patternInfo ctx env scrutE scrutT pat =
  case pat of
    PWildcard -> ("1", [])
    PVar n -> ("1", [(n, scrutE, scrutT)])
    PLitInt n -> ("(" ++ scrutE ++ " == " ++ show n ++ "LL)", [])
    PLitFloat f -> ("(" ++ scrutE ++ " == " ++ floatLit f ++ ")", [])
    PLitBool b -> ("(" ++ scrutE ++ " == " ++ (if b then "1" else "0") ++ ")", [])
    PLitString s -> ("x_string_equal(" ++ scrutE ++ ", xstr_new(\"" ++ cEscape s ++ "\"))", [])
    PLitChar c -> ("(" ++ scrutE ++ " == " ++ show (fromEnum c) ++ "LL)", [])
    PTuple _ -> ("1", [])
    PListPattern _ -> ("0", [])
    POr ps ->
      let parts = [ patternInfo ctx env scrutE scrutT p | p <- ps ]
          conds = map fst parts
          binds = concatMap snd parts
      in (intercalate " || " conds, binds)
    PConstructor _en vn subs ->
      case findVariant ctx vn of
        Nothing -> ("1", [])
        Just (en, vi, fts) ->
          let cond = "(" ++ scrutE ++ "->tag == " ++ show vi ++ ")"
              fieldNames = [ "f" ++ show vi ++ "_" ++ show j | j <- [0 .. length subs - 1] ]
              subBinds = concatMap (\(sub, fname, ft) ->
                                     let (_, bs) = patternInfo ctx env (scrutE ++ "->" ++ fname) ft sub
                                     in bs)
                                   (zip3 subs fieldNames fts)
              varBinds = [ (n, se, st)
                         | (sub, fname, ft) <- zip3 subs fieldNames fts
                         , PVar n <- [sub]
                         , let (se, st) = (scrutE ++ "->" ++ fname, ft) ]
          in (cond, subBinds)
  where
    _unused = (ctx, env)

findVariant :: Ctx -> String -> Maybe (String, Int, [XType])
findVariant ctx vn =
  case [ (en, i, fts) | (en, vs) <- ctxEnums ctx, (i, (v, fts)) <- zip [0..] vs, v == vn ] of
    (x : _) -> Just x
    [] -> Nothing

enumVariantOf :: Ctx -> String -> Maybe (String, String, [XType])
enumVariantOf ctx vn =
  case [ (en, v, fts) | (en, vs) <- ctxEnums ctx, (v, fts) <- vs, v == vn ] of
    (x : _) -> Just x
    [] -> Nothing

genWhenExpr :: Ctx -> Env -> Expr -> [(Pattern, Expr)] -> CG ([String], String)
genWhenExpr ctx env scrut arms = do
  let st = inferExpr ctx env scrut
  (spre, se) <- genExpr ctx env scrut
  tmp <- fresh "xwhen_"
  scrutTmp <- fresh "xscr_"
  let isSimple = case scrut of { EVar _ -> True; EInt _ -> True; _ -> False }
      (scrutDecl, scrutE) =
        if isSimple then ([], se)
        else ([ctype ctx (if st == TUnknown then TInt else st) ++ " " ++ scrutTmp ++ " = " ++ se ++ ";"], scrutTmp)
      armType (pat, body) =
        let binds = snd (patternInfo ctx env scrutE st pat)
            benv = [ (bn, bt) | (bn, _, bt) <- binds ] ++ env
        in inferExpr ctx benv body
      rtCandidates = [ armType arm | arm <- arms, armType arm /= TUnknown ]
      rt = case rtCandidates of
             (t : _) -> t
             [] -> if st == TUnknown then TInt else st
      decl = ctype ctx rt ++ " " ++ tmp ++ " = " ++ zeroFor ctx rt ++ ";"
  let genArm (pat, body) = do
        let (cond, binds) = patternInfo ctx env scrutE st pat
            bindLines = [ ctype ctx bt ++ " " ++ cname bn ++ " = " ++ be ++ ";" | (bn, be, bt) <- binds ]
            benv = [ (n, t) | (n, _, t) <- binds ] ++ env
        bodyLines <- genAssignValue ctx benv tmp rt body
        return (cond, bindLines ++ bodyLines)
      buildChain [] = []
      buildChain [(cond, lines)] = ["if (" ++ cond ++ ") {"] ++ lines ++ ["}"]
      buildChain ((cond, lines) : rest) =
        ["if (" ++ cond ++ ") {"] ++ lines ++ ["} else"] ++ buildChain rest
  armBlocks <- mapM genArm arms
  let chain = buildChain armBlocks
  return (spre ++ scrutDecl ++ [decl] ++ chain, tmp)

-- Calls ------------------------------------------------------------------

genCall :: Ctx -> Env -> Expr -> [Expr] -> CG ([String], String)
genCall ctx env f args =
  case f of
    EVar name ->
      case enumVariantOf ctx name of
        Just (en, vn, fts) -> genCtorCall ctx env en vn fts args
        Nothing ->
          case lookup name (ctxRecords ctx) of
            Just fields | length args == length fields ->
              genCtorCall ctx env name "" (map snd fields) args
            _ -> genNamedCall ctx env name args
    EField (EVar en) vn ->
      case enumVariantOf ctx vn of
        Just (en', vn', fts) | en' == en -> genCtorCall ctx env en' vn' fts args
        _ -> do
          (pre, _) <- genArgs ctx env args
          return (pre, "0 /* unknown constructor */")
    EField recv fname -> genMethod ctx env recv fname args
    _ -> do
      (fpre, fe) <- genExpr ctx env f
      (apre, aes) <- genArgs ctx env args
      return (fpre ++ apre, fe ++ "(" ++ intercalate ", " aes ++ ")")

genCtorCall :: Ctx -> Env -> String -> String -> [XType] -> [Expr] -> CG ([String], String)
genCtorCall ctx env en vn fts args = do
  (pre, aes) <- genArgs ctx env args
  let adjArgs = zipWith3 (\ft a ae -> adj (ctorFieldType ctx ft) (inferExpr ctx env a) ae) fts args aes
      fname = if vn == "" then "xmk_" ++ sanitize en
              else "xmk_" ++ sanitize en ++ "_" ++ sanitize vn
  return (pre, fname ++ "(" ++ intercalate ", " adjArgs ++ ")")
  where
    ctorFieldType _ (TNamed n) = TNamed n
    ctorFieldType _ t = t

genNamedCall :: Ctx -> Env -> String -> [Expr] -> CG ([String], String)
genNamedCall ctx env name args
  | name `elem` map fst builtinSigs = genBuiltin ctx env name args
  | otherwise =
      case lookup name (ctxSigs ctx) of
        Just (pts, _) -> do
          (pre, aes) <- genArgs ctx env args
          let adjArgs = [ adj (paramAt pts i) (inferExpr ctx env a) ae
                        | (i, a, ae) <- zip3 [0..] args aes ]
          return (pre, fnName name ++ "(" ++ intercalate ", " adjArgs ++ ")")
        Nothing -> do
          (pre, aes) <- genArgs ctx env args
          return (pre ++ ["/* unknown function: " ++ name ++ " */"], "0")

paramAt :: [XType] -> Int -> XType
paramAt pts i = case drop i pts of { (t : _) -> if t == TUnknown then TInt else t; [] -> TInt }

genBuiltin :: Ctx -> Env -> String -> [Expr] -> CG ([String], String)
genBuiltin ctx env name args = do
  (pre, aes) <- genArgs ctx env args
  let argT i = case drop i args of { (a : _) -> inferExpr ctx env a; [] -> TUnknown }
      a0 = case aes of { (x : _) -> x; [] -> "\"\"" }
      zero = "0"
      ex = case name of
             "print" | null args -> "x_print_string(xstr_new(\"\"))"
                     | argT 0 == TString -> "x_print_string(" ++ a0 ++ ")"
                     | argT 0 == TFloat -> "x_print_float_g(" ++ adj TFloat (argT 0) a0 ++ ")"
                     | argT 0 == TBool -> "x_print_bool(" ++ a0 ++ ")"
                     | otherwise -> "x_print_int((long long)(" ++ a0 ++ "))"
             "println" | null args -> "x_println_string(xstr_new(\"\"))"
                       | argT 0 == TString -> "x_println_string(" ++ a0 ++ ")"
                       | argT 0 == TFloat -> "x_println_float_g(" ++ adj TFloat (argT 0) a0 ++ ")"
                       | argT 0 == TBool -> "x_println_bool(" ++ a0 ++ ")"
                       | argT 0 == TChar -> "x_println_string(xstr_concat_char(xstr_new(\"\"), " ++ a0 ++ "))"
                       | otherwise -> "x_println_int((long long)(" ++ a0 ++ "))"
             "print_int" -> "x_print_int((long long)(" ++ a0 ++ "))"
             "println_int" -> "x_println_int((long long)(" ++ a0 ++ "))"
             "print_float" -> "x_print_float_g(" ++ adj TFloat (argT 0) a0 ++ ")"
             "println_float" -> if length args >= 2
                                  then "x_println_float_prec(" ++ adj TFloat (argT 0) a0 ++ ", " ++ aes !! 1 ++ ")"
                                  else "x_println_float_prec(" ++ adj TFloat (argT 0) a0 ++ ", 9LL)"
             "print_float_prec" -> "x_print_float_prec(" ++ adj TFloat (argT 0) a0 ++ ", " ++ aes !! 1 ++ ")"
             "println_float_prec" -> "x_println_float_prec(" ++ adj TFloat (argT 0) a0 ++ ", " ++ aes !! 1 ++ ")"
             "print_byte" -> "x_print_byte((long long)(" ++ a0 ++ "))"
             "print_char" -> "x_print_char_ll((long long)(" ++ a0 ++ "))"
             "print_character" -> "x_print_char_ll((long long)(" ++ a0 ++ "))"
             "print_string" -> "x_print_string(" ++ a0 ++ ")"
             "write_string" -> "x_print_string(" ++ a0 ++ ")"
             "read_all_input" -> "x_read_all_stdin()"
             "arg_count" -> "x_arg_count()"
             "command_arg_count" -> "x_arg_count()"
             "arg_at" -> "x_arg_at((long long)(" ++ a0 ++ "))"
             "command_arg" -> "x_arg_at((long long)(" ++ a0 ++ "))"
             "arg" -> "x_arg_at((long long)(" ++ a0 ++ "))"
             "parse_int" -> "x_parse_int(" ++ a0 ++ ")"
             "parse_integer" -> "x_parse_int(" ++ a0 ++ ")"
             "parse_float" -> "x_parse_float(" ++ a0 ++ ")"
             "len" -> "(" ++ a0 ++ "->len)"
             "length" -> "(" ++ a0 ++ "->len)"
             "string_length" -> "(" ++ a0 ++ "->len)"
             "substring" -> "x_substring(" ++ a0 ++ ", " ++ aes !! 1 ++ ", " ++ aes !! 2 ++ ")"
             "byte_at" -> "x_byte_at(" ++ a0 ++ ", " ++ aes !! 1 ++ ")"
             "char_at" -> "x_byte_at(" ++ a0 ++ ", " ++ aes !! 1 ++ ")"
             "replace_all" -> "x_replace_all(" ++ a0 ++ ", " ++ aes !! 1 ++ ", " ++ aes !! 2 ++ ")"
             "regex_replace_all" -> "x_regex_replace_all(" ++ a0 ++ ", " ++ aes !! 1 ++ ", " ++ aes !! 2 ++ ")"
             "count_regex" -> "x_count_regex(" ++ a0 ++ ", " ++ aes !! 1 ++ ")"
             "to_uppercase" -> "x_to_uppercase(" ++ a0 ++ ")"
             "to_lowercase" -> "x_to_lowercase(" ++ a0 ++ ")"
             "array_filled_int" -> "x_array_filled_int(" ++ a0 ++ ", " ++ aes !! 1 ++ ")"
             "array_filled_double" -> "x_array_filled_double(" ++ a0 ++ ", " ++ adj TFloat (argT 1) (aes !! 1) ++ ")"
             "array_filled_float" -> "x_array_filled_double(" ++ a0 ++ ", " ++ adj TFloat (argT 1) (aes !! 1) ++ ")"
             "sqrt" -> "x_sqrt(" ++ adj TFloat (argT 0) a0 ++ ")"
             "abs" -> if argT 0 == TFloat then "x_abs_float(" ++ a0 ++ ")" else "x_abs_int((long long)(" ++ a0 ++ "))"
             "floor" -> "floor(" ++ adj TFloat (argT 0) a0 ++ ")"
             "pow" -> "pow(" ++ adj TFloat (argT 0) a0 ++ ", " ++ adj TFloat (argT 1) (aes !! 1) ++ ")"
             "string_from_int" -> "xstr_concat_int(xstr_new(\"\"), " ++ a0 ++ ")"
             "format_int" -> "xstr_concat_int(xstr_new(\"\"), " ++ a0 ++ ")"
             "format_float" -> "x_format_float(" ++ adj TFloat (argT 0) a0 ++ ", " ++ aes !! 1 ++ ")"
             "push" -> zero
             _ -> zero
  case name of
    "push" | length args >= 2 -> do
      ev <- fresh "xev_"
      let arrT = inferExpr ctx env (args !! 0)
          elt = case elemType arrT of { TUnknown -> inferExpr ctx env (args !! 1); t -> t }
      return (pre ++ [ctype ctx elt ++ " " ++ ev ++ " = " ++ adj elt (inferExpr ctx env (args !! 1)) (aes !! 1) ++ ";",
                      "x_array_push(" ++ a0 ++ ", &" ++ ev ++ ");"], "0")
    "format_float" | length args >= 2 -> do
      buf <- fresh "xbuf_"
      str <- fresh "xstr_"
      let lines = [ "char " ++ buf ++ "[64];"
                  , "snprintf(" ++ buf ++ ", sizeof " ++ buf ++ ", \"%.*f\", (int)(" ++ aes !! 1 ++ "), " ++ adj TFloat (argT 0) a0 ++ ");"
                  , "XString *" ++ str ++ " = xstr_new(" ++ buf ++ ");" ]
      return (pre ++ lines, str)
    _ -> return (pre, ex)

genMethod :: Ctx -> Env -> Expr -> String -> [Expr] -> CG ([String], String)
genMethod ctx env recv mname args = do
  (rpre, re) <- genExpr ctx env recv
  (apre, aes) <- genArgs ctx env args
  let pre = rpre ++ apre
      rt = inferExpr ctx env recv
      ex = case mname of
             "push" -> "0"
             "len" -> "(" ++ re ++ "->len)"
             "length" -> "(" ++ re ++ "->len)"
             "sqrt" -> "x_sqrt(" ++ adj TFloat rt re ++ ")"
             "abs" -> if rt == TFloat then "x_abs_float(" ++ re ++ ")" else "x_abs_int((long long)(" ++ re ++ "))"
             "toString" -> toStringExpr rt re
             "show" -> toStringExpr rt re
             _ -> "0 /* unsupported method " ++ sanitize mname ++ " */"
  case mname of
    "push" -> case (args, aes) of
      (a0 : _, e0 : _) -> do
        ev <- fresh "xev_"
        let elt = case elemType rt of { TUnknown -> inferExpr ctx env a0; t -> t }
        return (pre ++ [ctype ctx elt ++ " " ++ ev ++ " = " ++ adj elt (inferExpr ctx env a0) e0 ++ ";",
                        "x_array_push(" ++ re ++ ", &" ++ ev ++ ");"], "0")
      _ -> return (pre, ex)
    _ -> return (pre, ex)
  where
    toStringExpr TFloat e = "xstr_concat_float(xstr_new(\"\"), " ++ e ++ ")"
    toStringExpr TBool e = "xstr_concat_bool(xstr_new(\"\"), " ++ e ++ ")"
    toStringExpr TString e = e
    toStringExpr _ e = "xstr_concat_int(xstr_new(\"\"), " ++ e ++ ")"

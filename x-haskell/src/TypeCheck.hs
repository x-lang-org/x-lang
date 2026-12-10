-- | Lightweight type elaboration for the Haskell X compiler.
-- Benchmark programs annotate parameters and returns; unannotated
-- bindings are inferred from literals, calls and operators.  Function
-- signatures are resolved by a short fixpoint over call sites and bodies.
module TypeCheck
  ( Ctx(..)
  , emptyCtx
  , buildCtx
  , inferExpr
  , inferBlock
  , isNumeric
  , elemType
  , showXType
  , builtinSigs
  , usedElemTypes
  ) where

import Ast
import Data.List (nub, intercalate)

data Ctx = Ctx
  { ctxSigs    :: [(String, ([XType], XType))]  -- function name -> (params, return)
  , ctxRecords :: [(String, [(String, XType)])]
  , ctxEnums   :: [(String, [(String, [XType])])]
  } deriving (Show)

emptyCtx :: Ctx
emptyCtx = Ctx [] [] []

showXType :: XType -> String
showXType TInt = "integer"
showXType TFloat = "float"
showXType TBool = "boolean"
showXType TString = "string"
showXType TChar = "character"
showXType TUnit = "unit"
showXType (TArray t) = "[" ++ showXType t ++ "]"
showXType (TFixedArray t n) = "[" ++ showXType t ++ "; " ++ show n ++ "]"
showXType (TNamed n) = n
showXType (TGeneric n t) = n ++ "<" ++ showXType t ++ ">"
showXType (TTuple ts) = "(" ++ intercalate ", " (map showXType ts) ++ ")"
showXType TUnknown = "unknown"
  where intercal sep [] = ""
        intercal sep [x] = x
        intercal sep (x:y:ys) = x ++ sep ++ intercal sep (y:ys)

isNumeric :: XType -> Bool
isNumeric TInt = True
isNumeric TFloat = True
isNumeric TChar = True
isNumeric _ = False

elemType :: XType -> XType
elemType (TArray t) = t
elemType (TFixedArray t _) = t
elemType TString = TInt
elemType _ = TUnknown

lookupSig :: Ctx -> String -> Maybe ([XType], XType)
lookupSig ctx n = lookup n (ctxSigs ctx)

-- Builtins visible to every program (mirrors the documented runtime surface).
builtinSigs :: [(String, ([XType], XType))]
builtinSigs =
  [ ("print", ([TUnknown], TUnit)), ("println", ([TUnknown], TUnit))
  , ("println_int", ([TInt], TUnit)), ("print_int", ([TInt], TUnit))
  , ("println_float", ([TFloat], TUnit)), ("print_float", ([TFloat], TUnit))
  , ("println_float_prec", ([TFloat, TInt], TUnit)), ("print_float_prec", ([TFloat, TInt], TUnit))
  , ("print_char", ([TInt], TUnit)), ("print_character", ([TInt], TUnit))
  , ("print_byte", ([TInt], TUnit))
  , ("print_string", ([TString], TUnit)), ("write_string", ([TString], TUnit))
  , ("read_all_input", ([], TString))
  , ("arg_count", ([], TInt)), ("command_arg_count", ([], TInt))
  , ("arg_at", ([TInt], TString)), ("command_arg", ([TInt], TString)), ("arg", ([TInt], TString))
  , ("parse_int", ([TString], TInt)), ("parse_integer", ([TString], TInt))
  , ("parse_float", ([TString], TFloat))
  , ("len", ([TUnknown], TInt)), ("length", ([TUnknown], TInt)), ("string_length", ([TString], TInt))
  , ("substring", ([TString, TInt, TInt], TString))
  , ("byte_at", ([TString, TInt], TInt)), ("char_at", ([TString, TInt], TInt))
  , ("replace_all", ([TString, TString, TString], TString))
  , ("regex_replace_all", ([TString, TString, TString], TString))
  , ("count_regex", ([TString, TString], TInt))
  , ("to_uppercase", ([TString], TString)), ("to_lowercase", ([TString], TString))
  , ("array_filled_int", ([TInt, TInt], TArray TInt))
  , ("array_filled_double", ([TInt, TFloat], TArray TFloat))
  , ("array_filled_float", ([TInt, TFloat], TArray TFloat))
  , ("push", ([TUnknown, TUnknown], TUnit))
  , ("sqrt", ([TFloat], TFloat)), ("abs", ([TUnknown], TUnknown))
  , ("floor", ([TFloat], TFloat)), ("pow", ([TFloat, TFloat], TFloat))
  , ("string_from_int", ([TInt], TString)), ("format_int", ([TInt], TString))
  , ("format_float", ([TFloat, TInt], TString))
  ]

buildCtx :: Program -> Ctx
buildCtx (Program decls) =
  let records = [ (n, fs) | DRecord n fs <- decls ]
      enums = [ (n, vs) | DEnum n vs <- decls ]
      base = Ctx builtinSigs records enums
      fnDecls = [ (n, ps, rt, body) | DFunction n ps rt body <- decls ]
      initSigs = [ (n, (map paramAnn ps, maybe TUnknown id rt)) | (n, ps, rt, _) <- fnDecls ]
      ctx0 = base { ctxSigs = mergeSigs builtinSigs initSigs }
      inferred = fixpoint ctx0 fnDecls 4
  in inferred
  where
    paramAnn (_, Just t) = t
    paramAnn _ = TUnknown
    mergeSigs a b = b ++ filter (\ (n, _) -> n `notElem` map fst b) a
    fixpoint ctx _ 0 = ctx
    fixpoint ctx fns rounds =
      let ctx' = inferParamsFromCalls ctx fns
          ctx'' = inferReturns ctx' fns
      in if ctxSigs ctx'' == ctxSigs ctx then ctx'' else fixpoint ctx'' fns (rounds - 1)

inferParamsFromCalls :: Ctx -> [(String, [Param], Maybe XType, Either [Stmt] Expr)] -> Ctx
inferParamsFromCalls ctx fns =
  let calls = concatMap collectCalls (map (\(_,_,_,b) -> eitherLU b) fns) ++ topCalls ctx
      -- collect argument types per (function, position)
      votes = [ (fname, i, inferExpr ctx [] arg)
              | (fname, args) <- calls
              , (i, arg) <- zip [0..] args ]
      updateOne (fname, (pts, rt)) =
        let declParams = case [ ps' | (fn, ps', _, _) <- fns, fn == fname ] of
                           (p:_) -> p
                           [] -> []
            newPts = [ case lookup i [(j,t) | (f,j,t) <- votes, f == fname, t /= TUnknown] of
                         Just t -> t
                         Nothing -> old
                     | (i, old) <- zip [0..] pts ]
        in (fname, (if null declParams then pts else newPts, rt))
      eitherLU (Right e) = e
      eitherLU (Left _) = EUnit
      topCalls _ = []
  in ctx { ctxSigs = map updateOne (ctxSigs ctx) }

-- NOTE: collectCalls walks one expression; statements are handled by a
-- dedicated walker below used inside inferReturns' environment building.
collectCalls :: Expr -> [(String, [Expr])]
collectCalls e =
  let here = case e of
        ECall (EVar f) args -> [(f, args)]
        _ -> []
      kids = case e of
        ECall f args -> f : args
        EMethod recv _ args -> recv : args
        EBinOp _ a b -> [a, b]
        EUnary _ a -> [a]
        EList xs -> xs
        ETuple xs -> xs
        EIndex a i -> [a, i]
        EField a _ -> [a]
        ERecordLit _ fvs -> map snd fvs
        EIf c t el -> [c, t, el]
        EWhen s arms -> s : concatMap (\(_, b) -> [b]) arms
        EBlock _ -> []
        ERange a b _ -> [a, b]
        ECast a _ -> [a]
        EPipe a b -> [a, b]
        ELambda _ b -> [b]
        _ -> []
  in here ++ concatMap collectCalls kids

inferReturns :: Ctx -> [(String, [Param], Maybe XType, Either [Stmt] Expr)] -> Ctx
inferReturns ctx fns =
  ctx { ctxSigs = map update (ctxSigs ctx) }
  where
    update (fname, (pts, rt)) =
      case [ (ps, body) | (n, ps, _, body) <- fns, n == fname ] of
        [] -> (fname, (pts, rt))
        ((ps, body) : _) ->
          let env = zip (map fst ps) pts
              inferred = case body of
                Right e -> inferExpr ctx env e
                Left stmts -> inferBlock ctx env stmts
          in (fname, (pts, if rt /= TUnknown then rt else inferred))

inferBlock :: Ctx -> [(String, XType)] -> [Stmt] -> XType
inferBlock ctx env stmts = go env stmts TUnit
  where
    go _ [] last = last
    go e (s : rest) _ =
      case s of
        SLet _ n ann v ->
          let t = case ann of { Just at -> at; Nothing -> inferExpr ctx e v }
          in go ((n, t) : e) rest TUnit
        SConst n ann v ->
          let t = case ann of { Just at -> at; Nothing -> inferExpr ctx e v }
          in go ((n, t) : e) rest TUnit
        SWhile _ body -> go e rest (inferBlock ctx e body)
        SFor var iter body ->
          let et = elemType (inferExpr ctx e iter)
              it = if iterIsRange iter then TInt else et
          in go ((var, it) : e) rest (inferBlock ctx e body)
        SExpr ex -> go e rest (inferExpr ctx e ex)
        SReturn ex -> inferExpr ctx e ex
        SAssign _ v -> go e rest (inferExpr ctx e v)
        SCompound _ _ v -> go e rest (inferExpr ctx e v)
        SBreak -> go e rest TUnit
        SContinue -> go e rest TUnit
        SDefer ex -> go e rest (inferExpr ctx e ex)
    iterIsRange (ERange _ _ _) = True
    iterIsRange _ = False

inferExpr :: Ctx -> [(String, XType)] -> Expr -> XType
inferExpr ctx env e =
  case e of
    EInt _ -> TInt
    EFloat _ -> TFloat
    EBool _ -> TBool
    EString _ -> TString
    EChar _ -> TChar
    EUnit -> TUnit
    EVar n ->
      case lookup n env of
        Just t | t /= TUnknown -> t
        _ -> case lookup n env of
               Just t -> t
               Nothing ->
                 case [ en | (en, vs) <- ctxEnums ctx, (vn, _) <- vs, vn == n ] of
                   (en:_) -> TNamed en
                   [] -> case lookup n (ctxRecords ctx) of
                           Just _ -> TNamed n
                           Nothing -> TUnknown
    EList [] -> TArray TUnknown
    EList (x : _) ->
      let t = inferExpr ctx env x
      in if all (\y -> inferExpr ctx env y == t || inferExpr ctx env y == TUnknown) (tailExprs e)
           then TArray t else TArray t
    ETuple xs -> TTuple (map (inferExpr ctx env) xs)
    ERecordLit n _ -> TNamed n
    ECall f args ->
      case f of
        EVar name ->
          case lookupSig ctx name of
            Just (_, rt) | rt /= TUnknown -> rt
            _ ->
              case enumVariantType ctx name args (inferExpr ctx env) of
                Just t -> t
                Nothing ->
                  case lookup name (ctxRecords ctx) of
                    Just _ -> TNamed name
                    Nothing -> case lookup name env of
                                 Just (TNamed en) -> TNamed en
                                 _ -> TUnknown
        EField (EVar en) vn ->
          let _ = en
          in case [ TNamed en' | (en', vs) <- ctxEnums ctx, (v, _) <- vs, v == vn ] of
               (t:_) -> t
               [] -> TUnknown
        _ -> TUnknown
    EMethod _ name _ -> methodReturn ctx name
    EIndex a i ->
      let at = inferExpr ctx env a
          _ = inferExpr ctx env i
      in elemType at
    EField a fname ->
      case inferExpr ctx env a of
        TNamed rn ->
          case lookup rn (ctxRecords ctx) of
            Just fields -> maybe TUnknown id (lookup fname fields)
            Nothing -> TUnknown
        _ -> TUnknown
    EBinOp op a b ->
      let ta = inferExpr ctx env a
          tb = inferExpr ctx env b
      in case op of
           "==" -> TBool; "!=" -> TBool; "<" -> TBool; ">" -> TBool
           "<=" -> TBool; ">=" -> TBool; "&&" -> TBool; "||" -> TBool
           "in" -> TBool
           "+" | ta == TString || tb == TString -> TString
           "+" | ta == TFloat || tb == TFloat -> TFloat
           "+" | isNumeric ta -> numResult ta tb
           "-" -> numResult ta tb
           "*" | ta == TFloat || tb == TFloat -> TFloat
           "*" -> numResult ta tb
           "/" -> if ta == TFloat || tb == TFloat then TFloat else numResult ta tb
           "%" -> TInt
           "&" -> if ta == TBool && tb == TBool then TBool else TInt
           "|" -> if ta == TBool && tb == TBool then TBool else TInt
           "^" -> TInt; "<<" -> TInt; ">>" -> TInt
           _ -> TUnknown
    EUnary op a ->
      let ta = inferExpr ctx env a
      in if op == "!" then TBool else ta
    EIf _ t el ->
      let tt = inferExpr ctx env t
          et = inferExpr ctx env el
      in if tt /= TUnit && tt /= TUnknown then tt else et
    EWhen _ arms ->
      case arms of
        [] -> TUnit
        (_, b) : _ -> inferExpr ctx env b
    EBlock stmts -> inferBlock ctx env stmts
    ERange _ _ _ -> TArray TInt
    ECast _ t -> t
    EPipe a f ->
      case f of
        ECall _ args -> inferExpr ctx env (ECall f (a : args)) `seq` inferExpr ctx env f
        _ -> inferExpr ctx env f
    ELambda _ _ -> TUnknown
  where
    tailExprs (EList xs) = xs
    tailExprs _ = []
    numResult TFloat _ = TFloat
    numResult _ TFloat = TFloat
    numResult TInt _ = TInt
    numResult _ TInt = TInt
    numResult t _ = t
    enumVariantType ctx' vn _args _inf =
      case [ TNamed en | (en, vs) <- ctxEnums ctx', (v, _) <- vs, v == vn ] of
        (t:_) -> Just t
        [] -> Nothing

methodReturn :: Ctx -> String -> XType
methodReturn _ "len" = TInt
methodReturn _ "length" = TInt
methodReturn _ "push" = TUnit
methodReturn _ "pop" = TUnknown
methodReturn _ "sqrt" = TFloat
methodReturn _ "abs" = TUnknown
methodReturn _ _ = TUnknown

-- The set of distinct array element types used in a program, for prelude
-- emission decisions in the C backend.
usedElemTypes :: Program -> [XType]
usedElemTypes (Program decls) = nub (concatMap goDecl decls)
  where
    goDecl (DFunction _ ps rt body) =
      [ t | (_, Just t) <- ps ] ++ maybe [] (:[]) rt ++ goBody body
    goDecl (DRecord _ fs) = [ t | (_, t) <- fs ]
    goDecl (DEnum _ vs) = concatMap snd vs
    goDecl (DStmt s) = goStmt s
    goBody (Right e) = goExpr e
    goBody (Left ss) = concatMap goStmt ss
    goStmt (SLet _ _ ann v) = maybe [] (:[]) ann ++ goExpr v
    goStmt (SAssign a b) = goExpr a ++ goExpr b
    goStmt (SCompound _ a b) = goExpr a ++ goExpr b
    goStmt (SExpr e) = goExpr e
    goStmt (SReturn e) = goExpr e
    goStmt (SWhile c b) = goExpr c ++ concatMap goStmt b
    goStmt (SFor _ i b) = goExpr i ++ concatMap goStmt b
    goStmt (SDefer e) = goExpr e
    goStmt _ = []
    goExpr e =
      let here = case e of
            EList (x:_) -> [TArray (typeOfLit x)]
            _ -> []
          kids = case e of
            ECall f args -> f : args
            EMethod r _ args -> r : args
            EBinOp _ a b -> [a, b]
            EUnary _ a -> [a]
            EList xs -> xs
            ETuple xs -> xs
            EIndex a i -> [a, i]
            EField a _ -> [a]
            ERecordLit _ fvs -> map snd fvs
            EIf c t el -> [c, t, el]
            EWhen s arms -> s : map snd arms
            EBlock ss -> [] -- statements counted via goBody at decl level
            ERange a b _ -> [a, b]
            ECast a _ -> [a]
            EPipe a b -> [a, b]
            ELambda _ b -> [b]
            _ -> []
      in here ++ concatMap goExpr kids
    typeOfLit (EInt _) = TInt
    typeOfLit (EFloat _) = TFloat
    typeOfLit (EString _) = TString
    typeOfLit (EChar _) = TChar
    typeOfLit (EBool _) = TBool
    typeOfLit _ = TUnknown

-- | Abstract syntax for the X subset compiled by the Haskell backend.
-- The grammar mirrors SPEC.md: full-word keywords, `function`, `let`/`mutable`,
-- `when .. is .. => ..` pattern matching, records and enums.
module Ast where

data XType
  = TInt
  | TFloat
  | TBool
  | TString
  | TChar
  | TUnit
  | TArray XType          -- dynamic list [T]
  | TFixedArray XType Int -- fixed array [T; N]
  | TNamed String         -- record / enum / other named type
  | TGeneric String XType -- Optional<T> etc.
  | TTuple [XType]
  | TUnknown
  deriving (Eq, Show)

data Pattern
  = PWildcard
  | PVar String
  | PLitInt Integer
  | PLitFloat Double
  | PLitBool Bool
  | PLitString String
  | PLitChar Char
  | PConstructor String String [Pattern] -- Enum.Variant(pats) or Variant(pats)
  | PTuple [Pattern]
  | POr [Pattern]
  | PListPattern [Pattern]
  deriving (Show)

data Expr
  = EInt Integer
  | EFloat Double
  | EBool Bool
  | EString String
  | EChar Char
  | EUnit
  | EVar String
  | EList [Expr]
  | ETuple [Expr]
  | ERecordLit String [(String, Expr)]       -- Point { x: 1.0, y: 2.0 }
  | ECall Expr [Expr]                        -- f(args), incl. Enum.Variant(args)
  | EIndex Expr Expr                         -- a[i]
  | EField Expr String                       -- a.b
  | EMethod Expr String [Expr]               -- a.b(args)
  | EBinOp String Expr Expr
  | EUnary String Expr
  | EIf Expr Expr Expr                       -- cond, then, else (else may be EUnit)
  | EWhen Expr [(Pattern, Expr)]
  | EBlock [Stmt]                            -- statements, last ExprStmt is value
  | ERange Expr Expr Bool                    -- a..b, a..=b (inclusive flag)
  | ECast Expr XType                         -- x as T
  | EPipe Expr Expr                          -- a |> f(...)
  | ELambda [String] Expr
  deriving (Show)

data Stmt
  = SLet Bool String (Maybe XType) Expr      -- mutable?, name, annotation, value
  | SConst String (Maybe XType) Expr         -- compile-time-style constant binding
  | SAssign Expr Expr                        -- target = value (var/index/field)
  | SCompound String Expr Expr               -- name += expr stored as op
  | SExpr Expr
  | SReturn Expr
  | SBreak
  | SContinue
  | SWhile Expr [Stmt]
  | SFor String Expr [Stmt]
  | SDefer Expr
  deriving (Show)

type Param = (String, Maybe XType)

data Decl
  = DFunction String [Param] (Maybe XType) (Either [Stmt] Expr)
  | DRecord String [(String, XType)]
  | DEnum String [(String, [XType])]          -- name, [(variant, field types)]
  | DStmt Stmt                                -- top-level statement (entry point)
  deriving (Show)

newtype Program = Program [Decl] deriving (Show)

with SPARK.Big_Reals; use SPARK.Big_Reals;
with Theory.Algebra;  use Theory.Algebra;
with Theory.Dense;    use Theory.Dense;

--  Theorems 1 and 2 of docs/theory.md for the problem
--
--     minimize    1/2 x' H x + G' x
--     subject to  Lower <= A x <= Upper

package Theory.Theorems with SPARK_Mode, Ghost is

   --  Limits

   --  Lower and Upper have a meaning only if the limit exists.
   type Limit_Pair is record
      Has_Lower, Has_Upper : Boolean;
      Lower, Upper         : Valid_Big_Real;
   end record;

   type Limit_Pairs is array (Positive range <>) of Limit_Pair;

   function Has_Size (Limits : Limit_Pairs; Count : Size) return Boolean
   is (Limits'First = 1 and then Limits'Last = Count);

   function Is_Within (Value : Valid_Big_Real; Limits : Limit_Pair) return Boolean
   is ((if Limits.Has_Lower then Limits.Lower <= Value) and then (if Limits.Has_Upper then Value <= Limits.Upper));

   --  True if Lower <= A X <= Upper.
   function Is_Feasible (A : Real_Matrix; Limits : Limit_Pairs; X : Real_Vector) return Boolean
   with
     Global => null,
     Pre    => Is_Based (A) and then Has_Size (Limits, A'Last (1)) and then Has_Size (X, A'Last (2)),
     Post   =>
       Is_Feasible'Result
       = (for all Limit in 1 .. A'Last (1) => Is_Within (Row_Dot (A, Limit, X, A'Last (2)), Limits (Limit)));

   --  The limits after the move: a limit with a multiplier, and a limit that Value violates, move to Value.
   function Moved (Limits : Limit_Pair; Value, Multiplier : Valid_Big_Real) return Limit_Pair
   is (Has_Lower => Limits.Has_Lower,
       Has_Upper => Limits.Has_Upper,
       Lower     => (if Multiplier < To_Real (0) or else Value < Limits.Lower then Value else Limits.Lower),
       Upper     => (if Multiplier > To_Real (0) or else Value > Limits.Upper then Value else Limits.Upper));

   function Moved_Limits (A : Real_Matrix; Limits : Limit_Pairs; X, Multipliers : Real_Vector) return Limit_Pairs
   is ([for Limit in 1 .. A'Last (1) =>
          Moved (Limits (Limit), Row_Dot (A, Limit, X, A'Last (2)), Multipliers (Limit))])
   with
     Pre  =>
       Is_Based (A)
       and then Has_Size (Limits, A'Last (1))
       and then Has_Size (X, A'Last (2))
       and then Has_Size (Multipliers, A'Last (1)),
     Post =>
       Has_Size (Moved_Limits'Result, A'Last (1))
       and then (for all Limit in 1 .. A'Last (1) =>
                   Moved_Limits'Result (Limit)
                   = Moved (Limits (Limit), Row_Dot (A, Limit, X, A'Last (2)), Multipliers (Limit)));

   --  True if each multiplier that is not zero belongs to a limit that exists.
   function Have_Limits (Multipliers : Real_Vector; Limits : Limit_Pairs) return Boolean
   with
     Global => null,
     Pre    => Is_Based (Multipliers) and then Has_Size (Limits, Multipliers'Last),
     Post   =>
       Have_Limits'Result
       = (for all Limit in 1 .. Multipliers'Last =>
            (if Multipliers (Limit) > To_Real (0) then Limits (Limit).Has_Upper)
            and then (if Multipliers (Limit) < To_Real (0) then Limits (Limit).Has_Lower));

   --  The same condition as Merit.Exact.Moves_Within.
   function Moves_Within
     (Value, Multiplier : Valid_Big_Real; Limits : Limit_Pair; Move : Valid_Big_Real) return Boolean
   is ((if Limits.Has_Upper then Value - Limits.Upper <= Move)
       and then (if Limits.Has_Lower then Limits.Lower - Value <= Move)
       and then (if Multiplier > To_Real (0) then Limits.Has_Upper and then Limits.Upper - Value <= Move)
       and then (if Multiplier < To_Real (0) then Limits.Has_Lower and then Value - Limits.Lower <= Move));

   --  A limit that Moves_Within accepts moves by at most Move, and Value is within the moved limits.
   procedure Lemma_Move (Value, Multiplier : Valid_Big_Real; Limits : Limit_Pair; Move : Valid_Big_Real)
   with
     Global => null,
     Pre    => Move >= To_Real (0) and then Moves_Within (Value, Multiplier, Limits, Move),
     Post   =>
       Is_Within (Value, Moved (Limits, Value, Multiplier))
       and then (if Limits.Has_Lower then abs (Moved (Limits, Value, Multiplier).Lower - Limits.Lower) <= Move)
       and then (if Limits.Has_Upper then abs (Moved (Limits, Value, Multiplier).Upper - Limits.Upper) <= Move);

   --  Objective and residual

   --  X' H X
   function Curvature_Along (H : Real_Matrix; X : Real_Vector) return Valid_Big_Real
   is (Dot (X, Product (H, X)))
   with Pre => Is_Based (X) and then Has_Size (H, X'Last, X'Last);

   --  1/2 X' H X + G' X
   function Objective (H : Real_Matrix; G, X : Real_Vector) return Valid_Big_Real
   is (Curvature_Along (H, X) / To_Real (2) + Dot (G, X))
   with Pre => Is_Based (G) and then Has_Size (H, G'Last, G'Last) and then Has_Size (X, G'Last);

   --  H X + G + A' Multipliers
   function Residual
     (H : Real_Matrix; G : Real_Vector; A : Real_Matrix; X, Multipliers : Real_Vector) return Real_Vector
   is ([for Variable in 1 .. G'Last =>
          Row_Dot (H, Variable, X, G'Last) + G (Variable) + Column_Dot (A, Variable, Multipliers, A'Last (1))])
   with
     Pre  =>
       Is_Based (G)
       and then Has_Size (H, G'Last, G'Last)
       and then Is_Based (A)
       and then A'Last (2) = G'Last
       and then Has_Size (X, G'Last)
       and then Has_Size (Multipliers, A'Last (1)),
     Post =>
       Has_Size (Residual'Result, G'Last)
       and then (for all Variable in 1 .. G'Last =>
                   Residual'Result (Variable)
                   = Row_Dot (H, Variable, X, G'Last)
                     + G (Variable)
                     + Column_Dot (A, Variable, Multipliers, A'Last (1)));

   --  Theorems. X and Multipliers are the solution. They can be any vectors. Theorem 3 gives the condition on the
   --  curvature for each vector.

   function Have_Same_Sizes
     (H : Real_Matrix; G : Real_Vector; A : Real_Matrix; Limits : Limit_Pairs; X, Multipliers : Real_Vector)
      return Boolean
   is (Is_Based (G)
       and then Has_Size (H, G'Last, G'Last)
       and then Is_Based (A)
       and then A'Last (2) = G'Last
       and then Has_Size (Limits, A'Last (1))
       and then Has_Size (X, G'Last)
       and then Has_Size (Multipliers, A'Last (1)));

   --  No point Z within the moved limits has a smaller objective than X, if the gradient is G - Residual.
   procedure Theorem_1
     (H              : Real_Matrix;
      G              : Real_Vector;
      A              : Real_Matrix;
      Limits         : Limit_Pairs;
      X, Multipliers : Real_Vector;
      Z              : Real_Vector)
   with
     Global => null,
     Pre    =>
       Have_Same_Sizes (H, G, A, Limits, X, Multipliers)
       and then Is_Symmetric (H)
       and then Have_Limits (Multipliers, Limits)
       and then Has_Size (Z, G'Last)
       and then Is_Feasible (A, Moved_Limits (A, Limits, X, Multipliers), Z)
       and then Curvature_Along (H, Difference (Z, X)) >= To_Real (0),
     Post   =>
       Objective (H, Difference (G, Residual (H, G, A, X, Multipliers)), X)
       <= Objective (H, Difference (G, Residual (H, G, A, X, Multipliers)), Z);

   --  A point Y within the moved limits that is farther than Distance from X is not an optimum: the point Better is
   --  also within the moved limits and has a smaller objective.
   procedure Theorem_2
     (H                   : Real_Matrix;
      G                   : Real_Vector;
      A                   : Real_Matrix;
      Limits              : Limit_Pairs;
      X, Multipliers      : Real_Vector;
      Curvature, Distance : Valid_Big_Real;
      Y                   : Real_Vector;
      Better              : out Real_Vector)
   with
     Global => null,
     Pre    =>
       Have_Same_Sizes (H, G, A, Limits, X, Multipliers)
       and then Is_Symmetric (H)
       and then Have_Limits (Multipliers, Limits)
       and then Curvature > To_Real (0)
       and then Distance >= To_Real (0)
       and then Dot (Residual (H, G, A, X, Multipliers), Residual (H, G, A, X, Multipliers))
                <= (Distance * Curvature) * (Distance * Curvature)
       and then Has_Size (Y, G'Last)
       and then Better'First = 1
       and then Better'Last = G'Last
       and then Is_Feasible (A, Moved_Limits (A, Limits, X, Multipliers), Y)
       and then Curvature * Dot (Difference (X, Y), Difference (X, Y)) <= Curvature_Along (H, Difference (X, Y))
       and then Dot (Difference (X, Y), Difference (X, Y)) > Distance * Distance,
     Post   =>
       Is_Feasible (A, Moved_Limits (A, Limits, X, Multipliers), Better)
       and then Objective (H, G, Better) < Objective (H, G, Y);

end Theory.Theorems;

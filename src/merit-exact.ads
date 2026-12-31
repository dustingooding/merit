with SPARK.Big_Reals;  use SPARK.Big_Reals;
with Merit.Enclosures; use Merit.Enclosures;
with Merit.Problems;   use Merit.Problems;

--  The exact values that the checker encloses, as in docs/theory.md. This package exists only in the contracts.

package Merit.Exact with SPARK_Mode, Ghost is

   function Is_Consistent (Given : Problem; Answer : Solution) return Boolean
   is (Same_Sizes (Given, Answer) and then Has_Valid_Indexes (Given));

   --  Expressions and rows

   --  The first Count terms of the form.
   function Form_Sum (Given : Problem; Answer : Solution; Form : Positive; Count : Natural) return Big_Real
   is (if Count = 0
       then To_Real (0)
       else
         Form_Sum (Given, Answer, Form, Count - 1)
         + Real (Given.Forms (Form, Count)) * Real (Answer.Inputs (Count)))
   with
     Pre                =>
       Same_Sizes (Given, Answer) and then Form <= Given.Form_Count and then Count <= Given.Input_Count,
     Subprogram_Variant => (Decreases => Count);

   function Expression (Given : Problem; Answer : Solution; Index : Natural) return Big_Real
   is (if Index < Given.Input_Count
       then Real (Answer.Inputs (Index + 1))
       else Form_Sum (Given, Answer, Index - Given.Input_Count + 1, Given.Input_Count))
   with Pre => Same_Sizes (Given, Answer) and then Index < Given.Input_Count + Given.Form_Count;

   function Row_Value (Given : Problem; Answer : Solution; Index : Positive) return Big_Real
   is (Real (Given.Rows (Index).First_Coefficient) * Expression (Given, Answer, Given.Rows (Index).First)
       + (if Given.Rows (Index).Second = No_Index
          then To_Real (0)
          else Real (Given.Rows (Index).Second_Coefficient) * Expression (Given, Answer, Given.Rows (Index).Second))
       + (if Given.Rows (Index).Slack = No_Index
          then To_Real (0)
          else Real (Given.Rows (Index).Slack_Coefficient) * Real (Answer.Slacks (Given.Rows (Index).Slack + 1))))
   with Pre => Is_Consistent (Given, Answer) and then Index <= Given.Row_Count;

   --  Residual: r = H x + g + A' multipliers. The part A' multipliers goes through the expressions: the force on an
   --  expression is the sum of the multipliers of its rows times their coefficients.

   function Force_Of_First (Given : Problem; Answer : Solution; Row, Expression : Natural) return Big_Real
   is (if Given.Rows (Row).First = Expression
       then Real (Given.Rows (Row).First_Coefficient) * Real (Answer.Row_Multipliers (Row))
       else To_Real (0))
   with Pre => Same_Sizes (Given, Answer) and then Row in 1 .. Given.Row_Count;

   function Force_Of_Second (Given : Problem; Answer : Solution; Row, Expression : Natural) return Big_Real
   is (if Given.Rows (Row).Second = Expression
       then Real (Given.Rows (Row).Second_Coefficient) * Real (Answer.Row_Multipliers (Row))
       else To_Real (0))
   with Pre => Same_Sizes (Given, Answer) and then Row in 1 .. Given.Row_Count;

   function Force_On_Slack (Given : Problem; Answer : Solution; Row, Slack : Natural) return Big_Real
   is (if Given.Rows (Row).Slack = Slack
       then Real (Given.Rows (Row).Slack_Coefficient) * Real (Answer.Row_Multipliers (Row))
       else To_Real (0))
   with Pre => Same_Sizes (Given, Answer) and then Row in 1 .. Given.Row_Count;

   --  The force of the first Count rows on an expression.
   function Expression_Force
     (Given : Problem; Answer : Solution; Expression : Natural; Count : Natural) return Big_Real
   is (if Count = 0
       then To_Real (0)
       else
         Expression_Force (Given, Answer, Expression, Count - 1)
         + Force_Of_First (Given, Answer, Count, Expression)
         + Force_Of_Second (Given, Answer, Count, Expression))
   with
     Pre                => Same_Sizes (Given, Answer) and then Count <= Given.Row_Count,
     Subprogram_Variant => (Decreases => Count);

   --  The force of the first Count rows on a slack.
   function Slack_Force (Given : Problem; Answer : Solution; Slack : Natural; Count : Natural) return Big_Real
   is (if Count = 0
       then To_Real (0)
       else Slack_Force (Given, Answer, Slack, Count - 1) + Force_On_Slack (Given, Answer, Count, Slack))
   with
     Pre                => Same_Sizes (Given, Answer) and then Count <= Given.Row_Count,
     Subprogram_Variant => (Decreases => Count);

   --  The first Count terms of one row of H u.
   function Hessian_Sum (Given : Problem; Answer : Solution; Row : Positive; Count : Natural) return Big_Real
   is (if Count = 0
       then To_Real (0)
       else
         Hessian_Sum (Given, Answer, Row, Count - 1)
         + Real (if Row >= Count then Given.Hessian (Row, Count) else Given.Hessian (Count, Row))
           * Real (Answer.Inputs (Count)))
   with
     Pre                =>
       Same_Sizes (Given, Answer) and then Row <= Given.Input_Count and then Count <= Given.Input_Count,
     Subprogram_Variant => (Decreases => Count);

   --  The residual of an input without the forces on the forms.
   function Direct_Residual (Given : Problem; Answer : Solution; Input : Positive) return Big_Real
   is (Hessian_Sum (Given, Answer, Input, Given.Input_Count)
       + Real (Given.Gradient (Input))
       + Real (Answer.Input_Multipliers (Input))
       + Expression_Force (Given, Answer, Input - 1, Given.Row_Count))
   with Pre => Same_Sizes (Given, Answer) and then Input <= Given.Input_Count;

   --  The effect of the forces on the first Count forms.
   function Form_Force_Sum (Given : Problem; Answer : Solution; Input : Positive; Count : Natural) return Big_Real
   is (if Count = 0
       then To_Real (0)
       else
         Form_Force_Sum (Given, Answer, Input, Count - 1)
         + Real (Given.Forms (Count, Input))
           * Expression_Force (Given, Answer, Given.Input_Count + Count - 1, Given.Row_Count))
   with
     Pre                =>
       Same_Sizes (Given, Answer) and then Input <= Given.Input_Count and then Count <= Given.Form_Count,
     Subprogram_Variant => (Decreases => Count);

   function Slack_Residual (Given : Problem; Answer : Solution; Slack : Positive) return Big_Real
   is (Real (Given.Slack_Weight)
       + Real (Given.Slack_Weight) * Real (Answer.Slacks (Slack))
       + Real (Answer.Slack_Multipliers (Slack))
       + Slack_Force (Given, Answer, Slack - 1, Given.Row_Count))
   with Pre => Same_Sizes (Given, Answer) and then Slack <= Given.Slack_Count;

   --  The residual of a variable. The variables are the inputs, then the slacks.
   function Residual (Given : Problem; Answer : Solution; Variable : Positive) return Big_Real
   is (if Variable <= Given.Input_Count
       then
         Direct_Residual (Given, Answer, Variable) + Form_Force_Sum (Given, Answer, Variable, Given.Form_Count)
       else Slack_Residual (Given, Answer, Variable - Given.Input_Count))
   with Pre => Same_Sizes (Given, Answer) and then Variable <= Given.Input_Count + Given.Slack_Count;

   --  The square of the Euclidean norm of the first Count residuals.
   function Residual_Squared (Given : Problem; Answer : Solution; Count : Natural) return Big_Real
   is (if Count = 0
       then To_Real (0)
       else
         Residual_Squared (Given, Answer, Count - 1)
         + Residual (Given, Answer, Count) * Residual (Given, Answer, Count))
   with
     Pre                => Same_Sizes (Given, Answer) and then Count <= Given.Input_Count + Given.Slack_Count,
     Subprogram_Variant => (Decreases => Count);

   --  Moves of the limits

   --  True if the moves of both limits of a pair are at most Move. A limit with a multiplier moves to Value, so it must
   --  exist. A limit without a multiplier moves only if Value violates it.
   function Moves_Within (Value : Big_Real; Multiplier, Lower, Upper : Factor; Move : Big_Real) return Boolean
   is ((if Upper < Infinite_Limit then Value - Real (Upper) <= Move)
       and then (if Lower > -Infinite_Limit then Real (Lower) - Value <= Move)
       and then (if Multiplier > 0.0 then Upper < Infinite_Limit and then Real (Upper) - Value <= Move)
       and then (if Multiplier < 0.0 then Lower > -Infinite_Limit and then Value - Real (Lower) <= Move));

   function Input_Moves_Within
     (Given : Problem; Answer : Solution; Input : Positive; Move : Big_Real) return Boolean
   is (Moves_Within
         (Real (Answer.Inputs (Input)),
          Answer.Input_Multipliers (Input),
          Given.Input_Lower (Input),
          Given.Input_Upper (Input),
          Move))
   with Pre => Same_Sizes (Given, Answer) and then Input <= Given.Input_Count;

   function Slack_Moves_Within
     (Given : Problem; Answer : Solution; Slack : Positive; Move : Big_Real) return Boolean
   is (Moves_Within (Real (Answer.Slacks (Slack)), Answer.Slack_Multipliers (Slack), 0.0, Infinite_Limit, Move))
   with Pre => Same_Sizes (Given, Answer) and then Slack <= Given.Slack_Count;

   function Row_Moves_Within (Given : Problem; Answer : Solution; Row : Positive; Move : Big_Real) return Boolean
   is (Moves_Within
         (Row_Value (Given, Answer, Row),
          Answer.Row_Multipliers (Row),
          Given.Rows (Row).Lower,
          Given.Rows (Row).Upper,
          Move))
   with Pre => Is_Consistent (Given, Answer) and then Row <= Given.Row_Count;

   function All_Moves_Within (Given : Problem; Answer : Solution; Move : Big_Real) return Boolean
   is (Move >= To_Real (0)
       and then (for all Input in 1 .. Given.Input_Count => Input_Moves_Within (Given, Answer, Input, Move))
       and then (for all Slack in 1 .. Given.Slack_Count => Slack_Moves_Within (Given, Answer, Slack, Move))
       and then (for all Row in 1 .. Given.Row_Count => Row_Moves_Within (Given, Answer, Row, Move)))
   with Pre => Is_Consistent (Given, Answer);

   --  Curvature

   --  The first Count terms of the scalar product of two rows of L.
   function Row_Product (L : Matrix; Left, Right : Positive; Count : Natural) return Big_Real
   is (if Count = 0
       then To_Real (0)
       else Row_Product (L, Left, Right, Count - 1) + Real (L (Left, Count)) * Real (L (Right, Count)))
   with
     Pre                =>
       L'First (1) = 1
       and then L'First (2) = 1
       and then Left <= L'Last (1)
       and then Right <= L'Last (1)
       and then Count <= L'Last (2),
     Subprogram_Variant => (Decreases => Count);

   --  An entry of H - Shift * I - L L' in the lower triangle. L is a lower triangular matrix.
   function Deviation (Hessian, L : Matrix; Shift : Factor; Row, Column : Positive) return Big_Real
   is (Real (Hessian (Row, Column))
       - (if Row = Column then Real (Shift) else To_Real (0))
       - Row_Product (L, Row, Column, Column))
   with
     Pre =>
       L'First (1) = 1
       and then L'First (2) = 1
       and then Hessian'First (1) = 1
       and then Hessian'First (2) = 1
       and then L'Last (1) = Hessian'Last (1)
       and then L'Last (2) = Hessian'Last (2)
       and then L'Last (1) = L'Last (2)
       and then Row <= L'Last (1)
       and then Column <= Row;

   --  True if the matrix L shows that no eigenvalue of the Hessian of all variables is below Curvature:
   --  docs/theory.md has the proof. This is not an expression function, because the provers would expand it in each
   --  contract that only passes it on.
   function Shows_Curvature (Given : Problem; L : Matrix; Shift : Factor; Curvature : Big_Real) return Boolean
   with
     Global => null,
     Pre    =>
       L'First (1) = 1
       and then L'First (2) = 1
       and then L'Last (1) = Given.Input_Count
       and then L'Last (2) = Given.Input_Count,
     Post   =>
       Shows_Curvature'Result
       = (Curvature <= Real (Given.Slack_Weight)
          and then Curvature <= Real (Shift)
          and then (for all Row in 1 .. Given.Input_Count =>
                      (for all Column in 1 .. Row =>
                         To_Real (Given.Input_Count) * abs Deviation (Given.Hessian, L, Shift, Row, Column)
                         <= Real (Shift) - Curvature)));

   --  Acceptance

   --  A move that is within a tolerance is also within a wider tolerance.
   procedure Lemma_Wider_Move (Given : Problem; Answer : Solution; Move, Wider_Move : Big_Real)
   with
     Global => null,
     Pre    =>
       Is_Consistent (Given, Answer) and then Move <= Wider_Move and then All_Moves_Within (Given, Answer, Move),
     Post   => All_Moves_Within (Given, Answer, Wider_Move);

   --  True if m <= Move and |r| / Curvature <= Distance, for the exact m and r, and L shows that no eigenvalue of the
   --  Hessian is below Curvature. The condition of the residual has no division and no square root:
   --  |r|² <= (Distance * Curvature)².
   function Meets_Tolerances
     (Given     : Problem;
      Answer    : Solution;
      L         : Matrix;
      Shift     : Factor;
      Curvature : Big_Real;
      Move      : Big_Real;
      Distance  : Big_Real) return Boolean
   with
     Global => null,
     Pre    =>
       Is_Consistent (Given, Answer)
       and then L'First (1) = 1
       and then L'First (2) = 1
       and then L'Last (1) = Given.Input_Count
       and then L'Last (2) = Given.Input_Count,
     Post   =>
       Meets_Tolerances'Result
       = (Curvature > To_Real (0)
          and then Distance >= To_Real (0)
          and then Shows_Curvature (Given, L, Shift, Curvature)
          and then All_Moves_Within (Given, Answer, Move)
          and then Residual_Squared (Given, Answer, Given.Input_Count + Given.Slack_Count)
                   <= (Distance * Curvature) * (Distance * Curvature));

end Merit.Exact;

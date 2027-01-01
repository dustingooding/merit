with SPARK.Big_Reals;  use SPARK.Big_Reals;
with Merit.Enclosures; use Merit.Enclosures;
with Merit.Exact;
with Merit.Problems;   use Merit.Problems;
with Theory.Dense;     use Theory.Dense;

--  The problem of Merit.Problems as the problem of docs/theory.md, with one matrix H for all variables and one row of A
--  for each limit pair. The lemmas show that Merit.Exact calculates with this problem.
--
--  The variables are the inputs, then the slacks. The limit pairs are those of the inputs, the slacks, and the rows.

package Theory.Connection with SPARK_Mode, Ghost is

   function Variable_Count (Given : Problem) return Dense.Size
   is (Given.Input_Count + Given.Slack_Count);

   function Limit_Count (Given : Problem) return Dense.Size
   is (Variable_Count (Given) + Given.Row_Count);

   --  Entries

   --  The coefficient of an input in an expression. The expression No_Index is zero.
   function Expression_Entry (Given : Problem; Expression : Integer; Input : Positive) return Valid_Big_Real
   is (if Expression = No_Index
       then To_Real (0)
       elsif Expression < Given.Input_Count
       then To_Real (if Expression = Input - 1 then 1 else 0)
       else Real (Given.Forms (Expression - Given.Input_Count + 1, Input)))
   with
     Pre =>
       Input <= Given.Input_Count and then Expression in No_Index .. Given.Input_Count + Given.Form_Count - 1;

   --  The coefficient of a variable in a row of the problem.
   function Row_Entry (Given : Problem; Row, Variable : Positive) return Valid_Big_Real
   is (if Variable <= Given.Input_Count
       then
         Real (Given.Rows (Row).First_Coefficient) * Expression_Entry (Given, Given.Rows (Row).First, Variable)
         + Real (Given.Rows (Row).Second_Coefficient) * Expression_Entry (Given, Given.Rows (Row).Second, Variable)
       elsif Given.Rows (Row).Slack = Variable - Given.Input_Count - 1
       then Real (Given.Rows (Row).Slack_Coefficient)
       else To_Real (0))
   with
     Pre => Has_Valid_Indexes (Given) and then Row <= Given.Row_Count and then Variable <= Variable_Count (Given);

   function Limit_Entry (Given : Problem; Limit, Variable : Positive) return Valid_Big_Real
   is (if Limit <= Variable_Count (Given)
       then To_Real (if Limit = Variable then 1 else 0)
       else Row_Entry (Given, Limit - Variable_Count (Given), Variable))
   with
     Pre => Has_Valid_Indexes (Given) and then Limit <= Limit_Count (Given) and then Variable <= Variable_Count (Given);

   --  Only the lower triangle of Given.Hessian counts.
   function Hessian_Entry (Given : Problem; Row, Column : Positive) return Valid_Big_Real
   is (if Row <= Given.Input_Count and then Column <= Given.Input_Count
       then Real (if Row >= Column then Given.Hessian (Row, Column) else Given.Hessian (Column, Row))
       elsif Row = Column
       then Real (Given.Slack_Weight)
       else To_Real (0))
   with Pre => Row <= Variable_Count (Given) and then Column <= Variable_Count (Given);

   --  The problem of docs/theory.md

   function Hessian (Given : Problem) return Real_Matrix
   is ([for Row in 1 .. Variable_Count (Given) =>
          [for Column in 1 .. Variable_Count (Given) => Hessian_Entry (Given, Row, Column)]])
   with
     Post =>
       Has_Size (Hessian'Result, Variable_Count (Given), Variable_Count (Given))
       and then (for all Row in 1 .. Variable_Count (Given) =>
                   (for all Column in 1 .. Variable_Count (Given) =>
                      Hessian'Result (Row, Column) = Hessian_Entry (Given, Row, Column)));

   function Gradient (Given : Problem) return Real_Vector
   is ([for Variable in 1 .. Variable_Count (Given) =>
          Real (if Variable <= Given.Input_Count then Given.Gradient (Variable) else Given.Slack_Weight)])
   with
     Post =>
       Has_Size (Gradient'Result, Variable_Count (Given))
       and then (for all Variable in 1 .. Variable_Count (Given) =>
                   Gradient'Result (Variable)
                   = Real (if Variable <= Given.Input_Count then Given.Gradient (Variable) else Given.Slack_Weight));

   function Limits_Matrix (Given : Problem) return Real_Matrix
   is ([for Limit in 1 .. Limit_Count (Given) =>
          [for Variable in 1 .. Variable_Count (Given) => Limit_Entry (Given, Limit, Variable)]])
   with
     Pre  => Has_Valid_Indexes (Given),
     Post =>
       Has_Size (Limits_Matrix'Result, Limit_Count (Given), Variable_Count (Given))
       and then (for all Limit in 1 .. Limit_Count (Given) =>
                   (for all Variable in 1 .. Variable_Count (Given) =>
                      Limits_Matrix'Result (Limit, Variable) = Limit_Entry (Given, Limit, Variable)));

   --  The solution of docs/theory.md

   function Point_Entry (Given : Problem; Answer : Solution; Variable : Positive) return Valid_Big_Real
   is (Real
         (if Variable <= Given.Input_Count
          then Answer.Inputs (Variable)
          else Answer.Slacks (Variable - Given.Input_Count)))
   with Pre => Same_Sizes (Given, Answer) and then Variable <= Variable_Count (Given);

   function Point (Given : Problem; Answer : Solution) return Real_Vector
   is ([for Variable in 1 .. Variable_Count (Given) => Point_Entry (Given, Answer, Variable)])
   with
     Pre  => Same_Sizes (Given, Answer),
     Post =>
       Has_Size (Point'Result, Variable_Count (Given))
       and then (for all Variable in 1 .. Variable_Count (Given) =>
                   Point'Result (Variable) = Point_Entry (Given, Answer, Variable));

   function Multiplier_Entry (Given : Problem; Answer : Solution; Limit : Positive) return Valid_Big_Real
   is (Real
         (if Limit <= Given.Input_Count
          then Answer.Input_Multipliers (Limit)
          elsif Limit <= Variable_Count (Given)
          then Answer.Slack_Multipliers (Limit - Given.Input_Count)
          else Answer.Row_Multipliers (Limit - Variable_Count (Given))))
   with Pre => Same_Sizes (Given, Answer) and then Limit <= Limit_Count (Given);

   function Multipliers (Given : Problem; Answer : Solution) return Real_Vector
   is ([for Limit in 1 .. Limit_Count (Given) => Multiplier_Entry (Given, Answer, Limit)])
   with
     Pre  => Same_Sizes (Given, Answer),
     Post =>
       Has_Size (Multipliers'Result, Limit_Count (Given))
       and then (for all Limit in 1 .. Limit_Count (Given) =>
                   Multipliers'Result (Limit) = Multiplier_Entry (Given, Answer, Limit));

   --  The values of Merit.Exact

   --  The value a_i x of a limit pair, as Merit.Exact calculates it.
   function Limit_Value (Given : Problem; Answer : Solution; Limit : Positive) return Big_Real
   is (if Limit <= Variable_Count (Given)
       then Point_Entry (Given, Answer, Limit)
       else Merit.Exact.Row_Value (Given, Answer, Limit - Variable_Count (Given)))
   with Pre => Merit.Exact.Is_Consistent (Given, Answer) and then Limit <= Limit_Count (Given);

   --  Limit_Value is a_i x.
   procedure Lemma_Limit_Value (Given : Problem; Answer : Solution; Limit : Positive)
   with
     Global => null,
     Pre    => Merit.Exact.Is_Consistent (Given, Answer) and then Limit <= Limit_Count (Given),
     Post   =>
       Limit_Value (Given, Answer, Limit)
       = Row_Dot (Limits_Matrix (Given), Limit, Point (Given, Answer), Variable_Count (Given));

   --  The residual is H x + g + A' multipliers.
   procedure Lemma_Residual (Given : Problem; Answer : Solution; Variable : Positive)
   with
     Global => null,
     Pre    => Merit.Exact.Is_Consistent (Given, Answer) and then Variable <= Variable_Count (Given),
     Post   =>
       Merit.Exact.Residual (Given, Answer, Variable)
       = Row_Dot (Hessian (Given), Variable, Point (Given, Answer), Variable_Count (Given))
         + Gradient (Given) (Variable)
         + Column_Dot (Limits_Matrix (Given), Variable, Multipliers (Given, Answer), Limit_Count (Given));

end Theory.Connection;

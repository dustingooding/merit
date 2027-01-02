package body Theory.Connection with SPARK_Mode is

   package Exact renames Merit.Exact;

   --  Algebra. The lemmas see only real numbers, because the provers need too much time if they also see the problem.

   procedure Lemma_Add_Product (Factor_1, Part_1, Entry_1, Factor_2, Part_2, Entry_2, Value : Valid_Big_Real)
   with
     Global => null,
     Post   =>
       Factor_1 * (Part_1 + Entry_1 * Value) + Factor_2 * (Part_2 + Entry_2 * Value)
       = Factor_1 * Part_1 + Factor_2 * Part_2 + (Factor_1 * Entry_1 + Factor_2 * Entry_2) * Value;

   procedure Lemma_Add_Product (Factor_1, Part_1, Entry_1, Factor_2, Part_2, Entry_2, Value : Valid_Big_Real) is
   begin
      pragma Assert (Factor_1 * (Part_1 + Entry_1 * Value) = Factor_1 * Part_1 + Factor_1 * Entry_1 * Value);
      pragma Assert (Factor_2 * (Part_2 + Entry_2 * Value) = Factor_2 * Part_2 + Factor_2 * Entry_2 * Value);
   end Lemma_Add_Product;

   procedure Lemma_Distribute (Left, Right, Value : Valid_Big_Real)
   with Global => null, Post => (Left + Right) * Value = Left * Value + Right * Value;

   procedure Lemma_Distribute (Left, Right, Value : Valid_Big_Real) is null;

   --  Products with the point

   --  The part of the first Count inputs in the value of an expression.
   function Expression_Part
     (Given : Problem; Answer : Solution; Expression : Integer; Count : Natural) return Valid_Big_Real
   is (if Expression = No_Index
       then To_Real (0)
       elsif Expression < Given.Input_Count
       then (if Expression < Count then Real (Answer.Inputs (Expression + 1)) else To_Real (0))
       else Exact.Form_Sum (Given, Answer, Expression - Given.Input_Count + 1, Count))
   with
     Pre =>
       Same_Sizes (Given, Answer)
       and then Count <= Given.Input_Count
       and then Expression in No_Index .. Given.Input_Count + Given.Form_Count - 1;

   procedure Lemma_Next_Input (Given : Problem; Answer : Solution; Expression : Integer; Input : Positive)
   with
     Global => null,
     Pre    =>
       Same_Sizes (Given, Answer)
       and then Input <= Given.Input_Count
       and then Expression in No_Index .. Given.Input_Count + Given.Form_Count - 1,
     Post   =>
       Expression_Part (Given, Answer, Expression, Input)
       = Expression_Part (Given, Answer, Expression, Input - 1)
         + Expression_Entry (Given, Expression, Input) * Real (Answer.Inputs (Input));

   procedure Lemma_Next_Input (Given : Problem; Answer : Solution; Expression : Integer; Input : Positive) is null;

   --  The part of the inputs in the value of a row.
   function Row_Input_Part (Given : Problem; Answer : Solution; Row : Positive; Count : Natural) return Valid_Big_Real
   is (Real (Given.Rows (Row).First_Coefficient) * Expression_Part (Given, Answer, Given.Rows (Row).First, Count)
       + Real (Given.Rows (Row).Second_Coefficient)
         * Expression_Part (Given, Answer, Given.Rows (Row).Second, Count))
   with
     Pre =>
       Exact.Is_Consistent (Given, Answer) and then Row <= Given.Row_Count and then Count <= Given.Input_Count;

   procedure Lemma_Next_Input_Of_Row (Given : Problem; Answer : Solution; Row, Input : Positive)
   with
     Global => null,
     Pre    =>
       Exact.Is_Consistent (Given, Answer) and then Row <= Given.Row_Count and then Input <= Given.Input_Count,
     Post   =>
       Row_Input_Part (Given, Answer, Row, Input)
       = Row_Input_Part (Given, Answer, Row, Input - 1)
         + Row_Entry (Given, Row, Input) * Real (Answer.Inputs (Input));

   procedure Lemma_Next_Input_Of_Row (Given : Problem; Answer : Solution; Row, Input : Positive) is
      First  : constant Natural := Given.Rows (Row).First;
      Second : constant Integer := Given.Rows (Row).Second;
   begin
      Lemma_Next_Input (Given, Answer, First, Input);
      Lemma_Next_Input (Given, Answer, Second, Input);
      Lemma_Add_Product
        (Factor_1 => Real (Given.Rows (Row).First_Coefficient),
         Part_1   => Expression_Part (Given, Answer, First, Input - 1),
         Entry_1  => Expression_Entry (Given, First, Input),
         Factor_2 => Real (Given.Rows (Row).Second_Coefficient),
         Part_2   => Expression_Part (Given, Answer, Second, Input - 1),
         Entry_2  => Expression_Entry (Given, Second, Input),
         Value    => Real (Answer.Inputs (Input)));
   end Lemma_Next_Input_Of_Row;

   --  The part of the slacks in the value of a row.
   function Row_Slack_Part (Given : Problem; Answer : Solution; Row : Positive; Count : Natural) return Valid_Big_Real
   is (if Given.Rows (Row).Slack /= No_Index and then Given.Rows (Row).Slack < Count
       then Real (Given.Rows (Row).Slack_Coefficient) * Real (Answer.Slacks (Given.Rows (Row).Slack + 1))
       else To_Real (0))
   with
     Pre =>
       Exact.Is_Consistent (Given, Answer) and then Row <= Given.Row_Count and then Count <= Given.Slack_Count;

   procedure Lemma_Row_Inputs (Given : Problem; Answer : Solution; Row : Positive; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Exact.Is_Consistent (Given, Answer) and then Row <= Given.Row_Count and then Count <= Given.Input_Count,
     Post               =>
       Row_Dot (Limits_Matrix (Given), Variable_Count (Given) + Row, Point (Given, Answer), Count)
       = Row_Input_Part (Given, Answer, Row, Count),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Row_Inputs (Given : Problem; Answer : Solution; Row : Positive; Count : Natural) is
   begin
      if Count > 0 then
         Lemma_Row_Inputs (Given, Answer, Row, Count - 1);
         Lemma_Next_Input_Of_Row (Given, Answer, Row, Count);
         pragma Assert (Limits_Matrix (Given) (Variable_Count (Given) + Row, Count) = Row_Entry (Given, Row, Count));
      end if;
   end Lemma_Row_Inputs;

   procedure Lemma_Row_Slacks (Given : Problem; Answer : Solution; Row : Positive; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Exact.Is_Consistent (Given, Answer) and then Row <= Given.Row_Count and then Count <= Given.Slack_Count,
     Post               =>
       Row_Dot
         (Limits_Matrix (Given), Variable_Count (Given) + Row, Point (Given, Answer), Given.Input_Count + Count)
       = Row_Input_Part (Given, Answer, Row, Given.Input_Count) + Row_Slack_Part (Given, Answer, Row, Count),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Row_Slacks (Given : Problem; Answer : Solution; Row : Positive; Count : Natural) is
   begin
      if Count = 0 then
         Lemma_Row_Inputs (Given, Answer, Row, Given.Input_Count);
      else
         Lemma_Row_Slacks (Given, Answer, Row, Count - 1);
      end if;
   end Lemma_Row_Slacks;

   procedure Lemma_Row_Value (Given : Problem; Answer : Solution; Row : Positive)
   with
     Global => null,
     Pre    => Exact.Is_Consistent (Given, Answer) and then Row <= Given.Row_Count,
     Post   =>
       Exact.Row_Value (Given, Answer, Row)
       = Row_Input_Part (Given, Answer, Row, Given.Input_Count)
         + Row_Slack_Part (Given, Answer, Row, Given.Slack_Count);

   procedure Lemma_Row_Value (Given : Problem; Answer : Solution; Row : Positive) is
      First  : constant Natural := Given.Rows (Row).First;
      Second : constant Integer := Given.Rows (Row).Second;
   begin
      pragma
        Assert
          (Exact.Expression (Given, Answer, First) = Expression_Part (Given, Answer, First, Given.Input_Count));
      if Second /= No_Index then
         pragma
           Assert
             (Exact.Expression (Given, Answer, Second) = Expression_Part (Given, Answer, Second, Given.Input_Count));
      end if;
   end Lemma_Row_Value;

   --  The row of A for the limits of a variable has one entry.
   procedure Lemma_Variable_Limit (Given : Problem; Answer : Solution; Variable : Positive; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Exact.Is_Consistent (Given, Answer)
       and then Variable <= Variable_Count (Given)
       and then Count <= Variable_Count (Given),
     Post               =>
       Row_Dot (Limits_Matrix (Given), Variable, Point (Given, Answer), Count)
       = (if Variable <= Count then Point_Entry (Given, Answer, Variable) else To_Real (0)),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Variable_Limit (Given : Problem; Answer : Solution; Variable : Positive; Count : Natural) is
   begin
      if Count > 0 then
         Lemma_Variable_Limit (Given, Answer, Variable, Count - 1);
      end if;
   end Lemma_Variable_Limit;

   procedure Lemma_Limit_Value (Given : Problem; Answer : Solution; Limit : Positive) is
   begin
      if Limit <= Variable_Count (Given) then
         Lemma_Variable_Limit (Given, Answer, Limit, Variable_Count (Given));
      else
         Lemma_Row_Slacks (Given, Answer, Limit - Variable_Count (Given), Given.Slack_Count);
         Lemma_Row_Value (Given, Answer, Limit - Variable_Count (Given));
      end if;
   end Lemma_Limit_Value;

   --  The product H x

   --  The product for a variable, as Merit.Exact calculates it. Count is a number of variables.
   function Curvature_Part (Given : Problem; Answer : Solution; Variable : Positive; Count : Natural) return Big_Real
   is (if Variable <= Given.Input_Count
       then Exact.Hessian_Sum (Given, Answer, Variable, Integer'Min (Count, Given.Input_Count))
       elsif Variable <= Count
       then Real (Given.Slack_Weight) * Real (Answer.Slacks (Variable - Given.Input_Count))
       else To_Real (0))
   with
     Pre =>
       Same_Sizes (Given, Answer) and then Variable <= Variable_Count (Given) and then Count <= Variable_Count (Given);

   procedure Lemma_Hessian_Product (Given : Problem; Answer : Solution; Variable : Positive; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Same_Sizes (Given, Answer) and then Variable <= Variable_Count (Given) and then Count <= Variable_Count (Given),
     Post               =>
       Row_Dot (Hessian (Given), Variable, Point (Given, Answer), Count)
       = Curvature_Part (Given, Answer, Variable, Count),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Hessian_Product (Given : Problem; Answer : Solution; Variable : Positive; Count : Natural) is
   begin
      if Count > 0 then
         Lemma_Hessian_Product (Given, Answer, Variable, Count - 1);
      end if;
   end Lemma_Hessian_Product;

   --  The product A' multipliers

   --  Exact.Form_Force_Sum with the forces of the first Row_Count rows only.
   function Form_Force_Part
     (Given : Problem; Answer : Solution; Input : Positive; Count, Row_Count : Natural) return Valid_Big_Real
   is (if Count = 0
       then To_Real (0)
       else
         Form_Force_Part (Given, Answer, Input, Count - 1, Row_Count)
         + Real (Given.Forms (Count, Input))
           * Exact.Expression_Force (Given, Answer, Given.Input_Count + Count - 1, Row_Count))
   with
     Pre                =>
       Same_Sizes (Given, Answer)
       and then Input <= Given.Input_Count
       and then Count <= Given.Form_Count
       and then Row_Count <= Given.Row_Count,
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Form_Forces_Of_All_Rows
     (Given : Problem; Answer : Solution; Input : Positive; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Same_Sizes (Given, Answer) and then Input <= Given.Input_Count and then Count <= Given.Form_Count,
     Post               =>
       Form_Force_Part (Given, Answer, Input, Count, Given.Row_Count)
       = Exact.Form_Force_Sum (Given, Answer, Input, Count),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Form_Forces_Of_All_Rows
     (Given : Problem; Answer : Solution; Input : Positive; Count : Natural) is
   begin
      if Count > 0 then
         Lemma_Form_Forces_Of_All_Rows (Given, Answer, Input, Count - 1);
      end if;
   end Lemma_Form_Forces_Of_All_Rows;

   procedure Lemma_Form_Forces_Of_No_Row (Given : Problem; Answer : Solution; Input : Positive; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Same_Sizes (Given, Answer) and then Input <= Given.Input_Count and then Count <= Given.Form_Count,
     Post               => Form_Force_Part (Given, Answer, Input, Count, 0) = To_Real (0),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Form_Forces_Of_No_Row (Given : Problem; Answer : Solution; Input : Positive; Count : Natural) is
   begin
      if Count > 0 then
         Lemma_Form_Forces_Of_No_Row (Given, Answer, Input, Count - 1);
      end if;
   end Lemma_Form_Forces_Of_No_Row;

   --  The coefficient of an input in an expression, if the expression is one of the first Count forms.
   function Form_Entry (Given : Problem; Expression : Integer; Input : Positive; Count : Natural) return Valid_Big_Real
   is (if Expression in Given.Input_Count .. Given.Input_Count + Count - 1
       then Real (Given.Forms (Expression - Given.Input_Count + 1, Input))
       else To_Real (0))
   with Pre => Input <= Given.Input_Count and then Count <= Given.Form_Count;

   --  A force on one expression acts on an input through the last of Count forms only if it is this form.
   procedure Lemma_Next_Form
     (Given : Problem; Expression : Integer; Input, Count : Positive; Force : Valid_Big_Real)
   with
     Global => null,
     Pre    => Input <= Given.Input_Count and then Count <= Given.Form_Count,
     Post   =>
       Force * Form_Entry (Given, Expression, Input, Count)
       = Force * Form_Entry (Given, Expression, Input, Count - 1)
         + Real (Given.Forms (Count, Input))
           * (if Expression = Given.Input_Count + Count - 1 then Force else To_Real (0));

   procedure Lemma_Next_Form
     (Given : Problem; Expression : Integer; Input, Count : Positive; Force : Valid_Big_Real) is null;

   --  A force on one expression acts on an input directly or through the forms.
   procedure Lemma_Force_On_Expression
     (Given : Problem; Expression : Integer; Input : Positive; Coefficient, Multiplier : Valid_Big_Real)
   with
     Global => null,
     Pre    =>
       Input <= Given.Input_Count and then Expression in No_Index .. Given.Input_Count + Given.Form_Count - 1,
     Post   =>
       Coefficient * Expression_Entry (Given, Expression, Input) * Multiplier
       = (if Expression = Input - 1 then Coefficient * Multiplier else To_Real (0))
         + Coefficient * Multiplier * Form_Entry (Given, Expression, Input, Given.Form_Count);

   procedure Lemma_Force_On_Expression
     (Given : Problem; Expression : Integer; Input : Positive; Coefficient, Multiplier : Valid_Big_Real) is null;

   --  The effect of one row through the first Count forms.
   function Form_Forces_Of_Row
     (Given : Problem; Answer : Solution; Row, Input : Positive; Count : Natural) return Valid_Big_Real
   is (Real (Given.Rows (Row).First_Coefficient)
       * Real (Answer.Row_Multipliers (Row))
       * Form_Entry (Given, Given.Rows (Row).First, Input, Count)
       + Real (Given.Rows (Row).Second_Coefficient)
         * Real (Answer.Row_Multipliers (Row))
         * Form_Entry (Given, Given.Rows (Row).Second, Input, Count))
   with
     Pre =>
       Same_Sizes (Given, Answer)
       and then Row <= Given.Row_Count
       and then Input <= Given.Input_Count
       and then Count <= Given.Form_Count;

   --  The effect of one row through one form.
   function Form_Force_Of_Row
     (Given : Problem; Answer : Solution; Row, Input, Form : Positive) return Valid_Big_Real
   is (Real (Given.Forms (Form, Input))
       * Exact.Force_Of_First (Given, Answer, Row, Given.Input_Count + Form - 1)
       + Real (Given.Forms (Form, Input))
         * Exact.Force_Of_Second (Given, Answer, Row, Given.Input_Count + Form - 1))
   with
     Pre =>
       Same_Sizes (Given, Answer)
       and then Row <= Given.Row_Count
       and then Input <= Given.Input_Count
       and then Form <= Given.Form_Count;

   procedure Lemma_Next_Form_Of_Row (Given : Problem; Answer : Solution; Row, Input, Form : Positive)
   with
     Global => null,
     Pre    =>
       Same_Sizes (Given, Answer)
       and then Row <= Given.Row_Count
       and then Input <= Given.Input_Count
       and then Form <= Given.Form_Count,
     Post   =>
       Form_Forces_Of_Row (Given, Answer, Row, Input, Form)
       = Form_Forces_Of_Row (Given, Answer, Row, Input, Form - 1)
         + Form_Force_Of_Row (Given, Answer, Row, Input, Form);

   procedure Lemma_Next_Form_Of_Row (Given : Problem; Answer : Solution; Row, Input, Form : Positive) is
      Multiplier : constant Valid_Big_Real := Real (Answer.Row_Multipliers (Row));
   begin
      Lemma_Next_Form
        (Given, Given.Rows (Row).First, Input, Form, Real (Given.Rows (Row).First_Coefficient) * Multiplier);
      Lemma_Next_Form
        (Given, Given.Rows (Row).Second, Input, Form, Real (Given.Rows (Row).Second_Coefficient) * Multiplier);
   end Lemma_Next_Form_Of_Row;

   procedure Lemma_Next_Row_Of_Form (Given : Problem; Answer : Solution; Row, Input, Form : Positive)
   with
     Global => null,
     Pre    =>
       Same_Sizes (Given, Answer)
       and then Row <= Given.Row_Count
       and then Input <= Given.Input_Count
       and then Form <= Given.Form_Count,
     Post   =>
       Real (Given.Forms (Form, Input))
       * Exact.Expression_Force (Given, Answer, Given.Input_Count + Form - 1, Row)
       = Real (Given.Forms (Form, Input))
         * Exact.Expression_Force (Given, Answer, Given.Input_Count + Form - 1, Row - 1)
         + Form_Force_Of_Row (Given, Answer, Row, Input, Form);

   procedure Lemma_Next_Row_Of_Form (Given : Problem; Answer : Solution; Row, Input, Form : Positive) is null;

   procedure Lemma_Next_Row (Given : Problem; Answer : Solution; Row, Input : Positive; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Same_Sizes (Given, Answer)
       and then Row <= Given.Row_Count
       and then Input <= Given.Input_Count
       and then Count <= Given.Form_Count,
     Post               =>
       Form_Force_Part (Given, Answer, Input, Count, Row)
       = Form_Force_Part (Given, Answer, Input, Count, Row - 1)
         + Form_Forces_Of_Row (Given, Answer, Row, Input, Count),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Next_Row (Given : Problem; Answer : Solution; Row, Input : Positive; Count : Natural) is
   begin
      if Count > 0 then
         Lemma_Next_Row (Given, Answer, Row, Input, Count - 1);
         Lemma_Next_Form_Of_Row (Given, Answer, Row, Input, Count);
         Lemma_Next_Row_Of_Form (Given, Answer, Row, Input, Count);
      end if;
   end Lemma_Next_Row;

   --  The forces of one row on an input, directly and through the forms.
   procedure Lemma_Forces_Of_Row (Given : Problem; Answer : Solution; Row, Input : Positive)
   with
     Global => null,
     Pre    =>
       Exact.Is_Consistent (Given, Answer) and then Row <= Given.Row_Count and then Input <= Given.Input_Count,
     Post   =>
       Row_Entry (Given, Row, Input) * Real (Answer.Row_Multipliers (Row))
       = Exact.Force_Of_First (Given, Answer, Row, Input - 1)
         + Exact.Force_Of_Second (Given, Answer, Row, Input - 1)
         + Form_Forces_Of_Row (Given, Answer, Row, Input, Given.Form_Count);

   procedure Lemma_Forces_Of_Row (Given : Problem; Answer : Solution; Row, Input : Positive) is
      First      : constant Valid_Big_Real := Real (Given.Rows (Row).First_Coefficient);
      Second     : constant Valid_Big_Real := Real (Given.Rows (Row).Second_Coefficient);
      Multiplier : constant Valid_Big_Real := Real (Answer.Row_Multipliers (Row));
   begin
      Lemma_Distribute
        (First * Expression_Entry (Given, Given.Rows (Row).First, Input),
         Second * Expression_Entry (Given, Given.Rows (Row).Second, Input),
         Multiplier);
      Lemma_Force_On_Expression (Given, Given.Rows (Row).First, Input, First, Multiplier);
      Lemma_Force_On_Expression (Given, Given.Rows (Row).Second, Input, Second, Multiplier);
   end Lemma_Forces_Of_Row;

   --  The column of A has one entry in the limits of the variables.
   procedure Lemma_Multiplier_Of_Variable
     (Given : Problem; Answer : Solution; Variable : Positive; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Exact.Is_Consistent (Given, Answer)
       and then Variable <= Variable_Count (Given)
       and then Count <= Variable_Count (Given),
     Post               =>
       Column_Dot (Limits_Matrix (Given), Variable, Multipliers (Given, Answer), Count)
       = (if Variable <= Count then Multiplier_Entry (Given, Answer, Variable) else To_Real (0)),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Multiplier_Of_Variable
     (Given : Problem; Answer : Solution; Variable : Positive; Count : Natural) is
   begin
      if Count > 0 then
         Lemma_Multiplier_Of_Variable (Given, Answer, Variable, Count - 1);
      end if;
   end Lemma_Multiplier_Of_Variable;

   procedure Lemma_Next_Term (M : Real_Matrix; X : Real_Vector; Column, Count : Positive)
   with
     Global => null,
     Pre    =>
       Is_Based (M)
       and then Is_Based (X)
       and then Column <= M'Last (2)
       and then Count <= M'Last (1)
       and then Count <= X'Last,
     Post   => Column_Dot (M, Column, X, Count) = Column_Dot (M, Column, X, Count - 1) + M (Count, Column) * X (Count);

   procedure Lemma_Next_Term (M : Real_Matrix; X : Real_Vector; Column, Count : Positive) is null;

   --  The effect of one more row on a variable. This is a lemma of its own, because the provers need many steps to find
   --  the entries of the matrix and the multipliers together with the forces.
   procedure Lemma_Next_Limit (Given : Problem; Answer : Solution; Variable, Row : Positive)
   with
     Global => null,
     Pre    =>
       Exact.Is_Consistent (Given, Answer) and then Variable <= Variable_Count (Given) and then Row <= Given.Row_Count,
     Post   =>
       Column_Dot (Limits_Matrix (Given), Variable, Multipliers (Given, Answer), Variable_Count (Given) + Row)
       = Column_Dot (Limits_Matrix (Given), Variable, Multipliers (Given, Answer), Variable_Count (Given) + Row - 1)
         + Row_Entry (Given, Row, Variable) * Real (Answer.Row_Multipliers (Row));

   procedure Lemma_Next_Limit (Given : Problem; Answer : Solution; Variable, Row : Positive) is
      Limit : constant Positive := Variable_Count (Given) + Row;
   begin
      Lemma_Next_Term (Limits_Matrix (Given), Multipliers (Given, Answer), Variable, Limit);
      pragma Assert (Limits_Matrix (Given) (Limit, Variable) = Row_Entry (Given, Row, Variable));
      pragma Assert (Multipliers (Given, Answer) (Limit) = Real (Answer.Row_Multipliers (Row)));
   end Lemma_Next_Limit;

   procedure Lemma_Forces_On_Input (Given : Problem; Answer : Solution; Input : Positive; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Exact.Is_Consistent (Given, Answer) and then Input <= Given.Input_Count and then Count <= Given.Row_Count,
     Post               =>
       Column_Dot (Limits_Matrix (Given), Input, Multipliers (Given, Answer), Variable_Count (Given) + Count)
       = Real (Answer.Input_Multipliers (Input))
         + Exact.Expression_Force (Given, Answer, Input - 1, Count)
         + Form_Force_Part (Given, Answer, Input, Given.Form_Count, Count),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Forces_On_Input (Given : Problem; Answer : Solution; Input : Positive; Count : Natural) is
   begin
      if Count = 0 then
         Lemma_Multiplier_Of_Variable (Given, Answer, Input, Variable_Count (Given));
         Lemma_Form_Forces_Of_No_Row (Given, Answer, Input, Given.Form_Count);
      else
         Lemma_Forces_On_Input (Given, Answer, Input, Count - 1);
         Lemma_Next_Limit (Given, Answer, Input, Count);
         Lemma_Next_Row (Given, Answer, Count, Input, Given.Form_Count);
         Lemma_Forces_Of_Row (Given, Answer, Count, Input);
      end if;
   end Lemma_Forces_On_Input;

   procedure Lemma_Forces_On_Slack (Given : Problem; Answer : Solution; Slack : Positive; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Exact.Is_Consistent (Given, Answer) and then Slack <= Given.Slack_Count and then Count <= Given.Row_Count,
     Post               =>
       Column_Dot
         (Limits_Matrix (Given),
          Given.Input_Count + Slack,
          Multipliers (Given, Answer),
          Variable_Count (Given) + Count)
       = Real (Answer.Slack_Multipliers (Slack)) + Exact.Slack_Force (Given, Answer, Slack - 1, Count),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Forces_On_Slack (Given : Problem; Answer : Solution; Slack : Positive; Count : Natural) is
   begin
      if Count = 0 then
         Lemma_Multiplier_Of_Variable (Given, Answer, Given.Input_Count + Slack, Variable_Count (Given));
      else
         Lemma_Forces_On_Slack (Given, Answer, Slack, Count - 1);
         Lemma_Next_Limit (Given, Answer, Given.Input_Count + Slack, Count);
      end if;
   end Lemma_Forces_On_Slack;

   procedure Lemma_Residual (Given : Problem; Answer : Solution; Variable : Positive) is
   begin
      Lemma_Hessian_Product (Given, Answer, Variable, Variable_Count (Given));
      if Variable <= Given.Input_Count then
         Lemma_Forces_On_Input (Given, Answer, Variable, Given.Row_Count);
         Lemma_Form_Forces_Of_All_Rows (Given, Answer, Variable, Given.Form_Count);
      else
         Lemma_Forces_On_Slack (Given, Answer, Variable - Given.Input_Count, Given.Row_Count);
      end if;
   end Lemma_Residual;

end Theory.Connection;

package body Merit.Residuals with SPARK_Mode is

   function Steps (Count : Natural) return Big_Real
   is (To_Real (Count) * Real (Largest_Step))
   with Ghost;

   --  True if Item encloses the exact value and is the sum of at most Count terms. This is not an expression function,
   --  because the provers would expand it for each element of an array that a loop does not change.
   function Encloses (Item : Enclosure; Exact : Big_Real; Count : Natural) return Boolean
   with
     Ghost,
     Global => null,
     Post   => Encloses'Result = (Contains (Item, Exact) and then Is_Within (Item, Steps (Count)));

   function Encloses (Item : Enclosure; Exact : Big_Real; Count : Natural) return Boolean
   is (Contains (Item, Exact) and then Is_Within (Item, Steps (Count)));

   procedure Evaluate_Expressions
     (Given : Problem; Answer : Solution; Values : out Small_Enclosure_Vector; Fits : out Boolean)
   is
      Inputs : constant Size := Given.Input_Count;
      Total  : Enclosure;
   begin
      Clear (Values);
      Fits := True;
      for Input in 1 .. Inputs loop
         Values (Input) := Exactly (Answer.Inputs (Input));
         pragma Loop_Invariant
           (for all Index in 1 .. Input =>
              Contains (Values (Index), Exact.Expression (Given, Answer, Index - 1)));
      end loop;
      for Form in 1 .. Given.Form_Count loop
         Total := Zero;
         for Input in 1 .. Inputs loop
            Total := Total + Product (Given.Forms (Form, Input), Answer.Inputs (Input));
            pragma Loop_Invariant (Contains (Total, Exact.Form_Sum (Given, Answer, Form, Input)));
            pragma Loop_Invariant (Is_Within (Total, Steps (Input)));
         end loop;
         if Is_Small (Total) then
            Values (Inputs + Form) := Total;
         else
            Fits := False;
         end if;
         pragma Loop_Invariant
           (if Fits
              then
                (for all Index in 1 .. Inputs + Form =>
                   Contains (Values (Index), Exact.Expression (Given, Answer, Index - 1))));
      end loop;
   end Evaluate_Expressions;

   --  Forces

   procedure Collect_Forces (Given : Problem; Answer : Solution; Forces : out Enclosure_Vector)
   with
     Global => null,
     Pre    =>
       Exact.Is_Consistent (Given, Answer)
       and then Forces'First = 1
       and then Forces'Last = Given.Input_Count + Given.Form_Count,
     Post   =>
       (for all Index in Forces'Range =>
          Encloses
            (Forces (Index),
             Exact.Expression_Force (Given, Answer, Index - 1, Given.Row_Count),
             2 * Given.Row_Count));

   procedure Collect_Forces (Given : Problem; Answer : Solution; Forces : out Enclosure_Vector) is
   begin
      Clear (Forces);
      for Row in 1 .. Given.Row_Count loop
         declare
            Item       : Problems.Row renames Given.Rows (Row);
            Multiplier : constant Factor := Answer.Row_Multipliers (Row);
         begin
            if Multiplier /= 0.0 then
               Forces (Item.First + 1) := Forces (Item.First + 1) + Product (Item.First_Coefficient, Multiplier);
               pragma Assert
                 (for all Index in Forces'Range =>
                    Encloses
                      (Forces (Index),
                       Exact.Expression_Force (Given, Answer, Index - 1, Row - 1)
                       + Exact.Force_Of_First (Given, Answer, Row, Index - 1),
                       2 * Row - 1));
               if Item.Second /= No_Index then
                  Forces (Item.Second + 1) :=
                    Forces (Item.Second + 1) + Product (Item.Second_Coefficient, Multiplier);
               end if;
            end if;
         end;
         pragma Loop_Invariant
           (for all Index in Forces'Range =>
              Encloses (Forces (Index), Exact.Expression_Force (Given, Answer, Index - 1, Row), 2 * Row));
      end loop;
   end Collect_Forces;

   --  Residuals

   procedure Evaluate_Direct_Residual
     (Given : Problem; Answer : Solution; Input : Positive; Force : Enclosure; Residual : out Enclosure)
   with
     Global => null,
     Pre    =>
       Same_Sizes (Given, Answer)
       and then Input <= Given.Input_Count
       and then Contains (Force, Exact.Expression_Force (Given, Answer, Input - 1, Given.Row_Count))
       and then Is_Within (Force, Real (Largest_Term)),
     Post   =>
       Encloses (Residual, Exact.Direct_Residual (Given, Answer, Input), Given.Input_Count + 3);

   procedure Evaluate_Direct_Residual
     (Given : Problem; Answer : Solution; Input : Positive; Force : Enclosure; Residual : out Enclosure) is
   begin
      Residual := Zero;
      for Column in 1 .. Input loop
         Residual := Residual + Product (Given.Hessian (Input, Column), Answer.Inputs (Column));
         pragma Loop_Invariant (Contains (Residual, Exact.Hessian_Sum (Given, Answer, Input, Column)));
         pragma Loop_Invariant (Is_Within (Residual, Steps (Column)));
      end loop;
      for Column in Input + 1 .. Given.Input_Count loop
         Residual := Residual + Product (Given.Hessian (Column, Input), Answer.Inputs (Column));
         pragma Loop_Invariant (Contains (Residual, Exact.Hessian_Sum (Given, Answer, Input, Column)));
         pragma Loop_Invariant (Is_Within (Residual, Steps (Column)));
      end loop;
      Residual := Residual + Exactly (Given.Gradient (Input));
      Residual := Residual + Exactly (Answer.Input_Multipliers (Input));
      Residual := Residual + Force;
   end Evaluate_Direct_Residual;

   --  The residual of an input with the effect of the forces on the first Forms forms.
   function Partial_Residual (Given : Problem; Answer : Solution; Input : Positive; Forms : Natural) return Big_Real
   is (Exact.Direct_Residual (Given, Answer, Input) + Exact.Form_Force_Sum (Given, Answer, Input, Forms))
   with
     Ghost,
     Pre => Same_Sizes (Given, Answer) and then Input <= Given.Input_Count and then Forms <= Given.Form_Count;

   --  Adds the effect of the force on one form.
   procedure Add_Form_Force
     (Given     : Problem;
      Answer    : Solution;
      Form      : Positive;
      Force     : Small_Enclosure;
      Residuals : in out Enclosure_Vector)
   with
     Global => null,
     Pre    =>
       Same_Sizes (Given, Answer)
       and then Form <= Given.Form_Count
       and then Contains
                  (Force, Exact.Expression_Force (Given, Answer, Given.Input_Count + Form - 1, Given.Row_Count))
       and then Residuals'First = 1
       and then Residuals'Last = Given.Input_Count + Given.Slack_Count
       and then (for all Input in 1 .. Given.Input_Count =>
                   Encloses
                     (Residuals (Input),
                      Partial_Residual (Given, Answer, Input, Form - 1),
                      Given.Input_Count + 3 + Form - 1)),
     Post   =>
       (for all Input in 1 .. Given.Input_Count =>
          Encloses (Residuals (Input), Partial_Residual (Given, Answer, Input, Form), Given.Input_Count + 3 + Form))
       and then (for all Index in Given.Input_Count + 1 .. Residuals'Last =>
                   Residuals (Index) = Residuals'Old (Index));

   procedure Add_Form_Force
     (Given     : Problem;
      Answer    : Solution;
      Form      : Positive;
      Force     : Small_Enclosure;
      Residuals : in out Enclosure_Vector) is
   begin
      for Input in 1 .. Given.Input_Count loop
         Residuals (Input) := Residuals (Input) + Product (Given.Forms (Form, Input), Force);
         Lemma_Product_Contains
           (Given.Forms (Form, Input),
            Force,
            Exact.Expression_Force (Given, Answer, Given.Input_Count + Form - 1, Given.Row_Count));
         pragma Assert
           (Contains
              (Residuals (Input),
               Partial_Residual (Given, Answer, Input, Form)));
         pragma Assert (Is_Within (Residuals (Input), Steps (Given.Input_Count + 3 + Form)));
         pragma Loop_Invariant
           (for all Index in 1 .. Input =>
              Encloses
                (Residuals (Index), Partial_Residual (Given, Answer, Index, Form), Given.Input_Count + 3 + Form));
         pragma Loop_Invariant
           (for all Index in Input + 1 .. Residuals'Last => Residuals (Index) = Residuals'Loop_Entry (Index));
      end loop;
   end Add_Form_Force;

   procedure Evaluate_Input_Residuals
     (Given     : Problem;
      Answer    : Solution;
      Forces    : Enclosure_Vector;
      Residuals : in out Enclosure_Vector;
      Fits      : out Boolean)
   with
     Global => null,
     Pre    =>
       Exact.Is_Consistent (Given, Answer)
       and then Forces'First = 1
       and then Forces'Last = Given.Input_Count + Given.Form_Count
       and then (for all Index in Forces'Range =>
                   Contains (Forces (Index), Exact.Expression_Force (Given, Answer, Index - 1, Given.Row_Count)))
       and then Residuals'First = 1
       and then Residuals'Last = Given.Input_Count + Given.Slack_Count,
     Post   =>
       (if Fits
        then
          (for all Input in 1 .. Given.Input_Count =>
             Contains (Residuals (Input), Exact.Residual (Given, Answer, Input))))
       and then (for all Index in Given.Input_Count + 1 .. Residuals'Last =>
                   Residuals (Index) = Residuals'Old (Index));

   procedure Evaluate_Input_Residuals
     (Given     : Problem;
      Answer    : Solution;
      Forces    : Enclosure_Vector;
      Residuals : in out Enclosure_Vector;
      Fits      : out Boolean)
   is
      Inputs : constant Size := Given.Input_Count;
   begin
      Fits := (for all Force of Forces => Is_Small (Force));
      if not Fits then
         return;
      end if;
      for Input in 1 .. Inputs loop
         Evaluate_Direct_Residual (Given, Answer, Input, Forces (Input), Residuals (Input));
         pragma Loop_Invariant
           (for all Index in 1 .. Input =>
              Encloses (Residuals (Index), Exact.Direct_Residual (Given, Answer, Index), Inputs + 3));
         pragma Loop_Invariant
           (for all Index in Inputs + 1 .. Residuals'Last => Residuals (Index) = Residuals'Loop_Entry (Index));
      end loop;
      for Form in 1 .. Given.Form_Count loop
         --  Most forms have no active row, so their force is exactly zero.
         if Forces (Inputs + Form) /= Zero then
            Add_Form_Force (Given, Answer, Form, Forces (Inputs + Form), Residuals);
         end if;
         pragma Loop_Invariant
           (for all Index in 1 .. Inputs =>
              Encloses (Residuals (Index), Partial_Residual (Given, Answer, Index, Form), Inputs + 3 + Form));
         pragma Loop_Invariant
           (for all Index in Inputs + 1 .. Residuals'Last => Residuals (Index) = Residuals'Loop_Entry (Index));
      end loop;
   end Evaluate_Input_Residuals;

   function Residual_Before_Rows (Given : Problem; Answer : Solution; Slack : Positive) return Big_Real
   is (Real (Given.Slack_Weight)
       + Real (Given.Slack_Weight) * Real (Answer.Slacks (Slack))
       + Real (Answer.Slack_Multipliers (Slack)))
   with Ghost, Pre => Same_Sizes (Given, Answer) and then Slack <= Given.Slack_Count;

   function Enclose_Residual_Before_Rows (Given : Problem; Answer : Solution; Slack : Positive) return Enclosure
   with
     Global => null,
     Pre    => Same_Sizes (Given, Answer) and then Slack <= Given.Slack_Count,
     Post   =>
       Encloses (Enclose_Residual_Before_Rows'Result, Residual_Before_Rows (Given, Answer, Slack), 3);

   function Enclose_Residual_Before_Rows (Given : Problem; Answer : Solution; Slack : Positive) return Enclosure is
      Total : Enclosure := Exactly (Given.Slack_Weight);
   begin
      Total := Total + Product (Given.Slack_Weight, Answer.Slacks (Slack));
      Total := Total + Exactly (Answer.Slack_Multipliers (Slack));
      return Total;
   end Enclose_Residual_Before_Rows;

   procedure Evaluate_Slack_Residuals (Given : Problem; Answer : Solution; Residuals : out Enclosure_Vector)
   with
     Global => null,
     Pre    =>
       Exact.Is_Consistent (Given, Answer)
       and then Residuals'First = 1
       and then Residuals'Last = Given.Input_Count + Given.Slack_Count,
     Post   =>
       (for all Variable in Given.Input_Count + 1 .. Residuals'Last =>
          Contains (Residuals (Variable), Exact.Residual (Given, Answer, Variable)));

   procedure Evaluate_Slack_Residuals (Given : Problem; Answer : Solution; Residuals : out Enclosure_Vector) is
      Inputs : constant Size := Given.Input_Count;
   begin
      Clear (Residuals);
      for Variable in Inputs + 1 .. Residuals'Last loop
         Residuals (Variable) := Enclose_Residual_Before_Rows (Given, Answer, Variable - Inputs);
         pragma Loop_Invariant
           (for all Index in Inputs + 1 .. Variable =>
              Encloses (Residuals (Index), Residual_Before_Rows (Given, Answer, Index - Inputs), 3));
      end loop;
      for Row in 1 .. Given.Row_Count loop
         declare
            Item       : Problems.Row renames Given.Rows (Row);
            Multiplier : constant Factor := Answer.Row_Multipliers (Row);
            Variable   : constant Natural := Inputs + Item.Slack + 1;
         begin
            if Multiplier /= 0.0 and then Item.Slack /= No_Index then
               Residuals (Variable) := Residuals (Variable) + Product (Item.Slack_Coefficient, Multiplier);
            end if;
         end;
         pragma Loop_Invariant
           (for all Index in Inputs + 1 .. Residuals'Last =>
              Encloses
                (Residuals (Index),
                 Residual_Before_Rows (Given, Answer, Index - Inputs)
                 + Exact.Slack_Force (Given, Answer, Index - Inputs - 1, Row),
                 3 + Row));
      end loop;
   end Evaluate_Slack_Residuals;

   --  Norm

   procedure Lemma_Square_Order (Value : Big_Real; Magnitude : Factor)
   with
     Ghost,
     Global => null,
     Pre    => -Real (Magnitude) <= Value and then Value <= Real (Magnitude),
     Post   => Value * Value <= Real (Magnitude) * Real (Magnitude);

   procedure Lemma_Square_Order (Value : Big_Real; Magnitude : Factor) is
   begin
      pragma Assert ((Real (Magnitude) - Value) * (Real (Magnitude) + Value) >= To_Real (0));
   end Lemma_Square_Order;

   --  The sum of the squares of the magnitudes is at least the square of the norm of the residual.
   procedure Lemma_Norm (Given : Problem; Answer : Solution; Residuals : Enclosure_Vector; Magnitudes : Vector)
   with
     Ghost,
     Global => null,
     Pre    =>
       Same_Sizes (Given, Answer)
       and then Residuals'First = 1
       and then Residuals'Last = Given.Input_Count + Given.Slack_Count
       and then Magnitudes'First = 1
       and then Magnitudes'Last = Residuals'Last
       and then (for all Index in Residuals'Range =>
                   Contains (Residuals (Index), Exact.Residual (Given, Answer, Index)))
       and then (for all Index in Residuals'Range =>
                   Real (Magnitudes (Index)) >= Real (Residuals (Index).High)
                   and then Real (Magnitudes (Index)) >= -Real (Residuals (Index).Low)),
     Post   =>
       Exact.Residual_Squared (Given, Answer, Residuals'Last)
       <= Exact_Sum_Of_Products (Magnitudes, Magnitudes, Residuals'Last);

   procedure Lemma_Norm (Given : Problem; Answer : Solution; Residuals : Enclosure_Vector; Magnitudes : Vector) is
   begin
      for Variable in Residuals'Range loop
         pragma Assert (Contains (Residuals (Variable), Exact.Residual (Given, Answer, Variable)));
         Lemma_Square_Order (Exact.Residual (Given, Answer, Variable), Magnitudes (Variable));
         pragma Loop_Invariant
           (Exact.Residual_Squared (Given, Answer, Variable)
            <= Exact_Sum_Of_Products (Magnitudes, Magnitudes, Variable));
      end loop;
   end Lemma_Norm;

   procedure Measure_Residual
     (Given      : Problem;
      Answer     : Solution;
      Forces     : out Enclosure_Vector;
      Residuals  : out Enclosure_Vector;
      Magnitudes : out Vector;
      Squared    : out Bound;
      Fits       : out Boolean) is
   begin
      Clear (Magnitudes);
      Squared := 0.0;
      Evaluate_Slack_Residuals (Given, Answer, Residuals);
      Collect_Forces (Given, Answer, Forces);
      Evaluate_Input_Residuals (Given, Answer, Forces, Residuals, Fits);
      Fits := Fits and then (for all Residual of Residuals => Is_Small (Residual));
      if not Fits then
         return;
      end if;
      for Variable in Residuals'Range loop
         Magnitudes (Variable) := Magnitude (Residuals (Variable));
         pragma Loop_Invariant
           (for all Index in 1 .. Variable =>
              Real (Magnitudes (Index)) >= Real (Residuals (Index).High)
              and then Real (Magnitudes (Index)) >= -Real (Residuals (Index).Low));
      end loop;
      Lemma_Norm (Given, Answer, Residuals, Magnitudes);
      Squared := Sum_Of_Products (Magnitudes, Magnitudes).High;
   end Measure_Residual;

end Merit.Residuals;

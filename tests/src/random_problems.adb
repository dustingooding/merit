package body Random_Problems is

   type Real_Vector is array (Natural range <>) of Long_Float;

   procedure Generate (Source : Generator; Given : out Problem; Answer : out Solution) is
      Inputs : constant Size := Given.Input_Count;

      function Uniform (Low, High : Long_Float) return Long_Float
      is (Low + (High - Low) * Long_Float (Random (Source)));

      function Chance (Probability : Float) return Boolean
      is (Random (Source) < Probability);

      function Hessian_Entry (Row, Column : Positive) return Long_Float
      is (if Row >= Column then Given.Hessian (Row, Column) else Given.Hessian (Column, Row));

      Root        : array (1 .. Inputs, 1 .. Inputs) of Long_Float;
      Expressions : Real_Vector (0 .. Inputs + Given.Form_Count - 1);
      Forces      : Real_Vector (Expressions'Range) := [others => 0.0];

      procedure Generate_Hessian is
         Sum : Long_Float;
      begin
         for Row in 1 .. Inputs loop
            for Column in 1 .. Inputs loop
               Root (Row, Column) := Uniform (-1.0, 1.0);
            end loop;
         end loop;
         Given.Hessian := [others => [others => 0.0]];
         for Row in 1 .. Inputs loop
            for Column in 1 .. Row loop
               Sum := (if Row = Column then Smallest_Eigenvalue else 0.0);
               for Index in 1 .. Inputs loop
                  Sum := Sum + Root (Row, Index) * Root (Column, Index);
               end loop;
               Given.Hessian (Row, Column) := Sum;
            end loop;
         end loop;
      end Generate_Hessian;

      procedure Evaluate_Expressions is
      begin
         for Input in 1 .. Inputs loop
            Expressions (Input - 1) := Answer.Inputs (Input);
         end loop;
         for Form in 1 .. Given.Form_Count loop
            Expressions (Inputs + Form - 1) := 0.0;
            for Input in 1 .. Inputs loop
               Expressions (Inputs + Form - 1) :=
                 Expressions (Inputs + Form - 1) + Given.Forms (Form, Input) * Answer.Inputs (Input);
            end loop;
         end loop;
      end Evaluate_Expressions;

      --  Multiplier: positive for an active upper limit, negative for an active lower limit
      procedure Generate_Row (Index : Positive; Slack : Integer; Multiplier : Long_Float) is
         Item  : Row renames Given.Rows (Index);
         Value : Long_Float;
      begin
         Item.First := Integer (Uniform (0.0, Long_Float (Expressions'Last)));
         Item.Second := (if Chance (0.5) then No_Index else Integer (Uniform (0.0, Long_Float (Expressions'Last))));
         Item.Slack := Slack;
         Item.First_Coefficient := Uniform (0.5, 2.0);
         Item.Second_Coefficient := (if Item.Second = No_Index then 0.0 else Uniform (-2.0, -0.5));
         Item.Slack_Coefficient := (if Slack = No_Index then 0.0 else -1.0);
         Value := Item.First_Coefficient * Expressions (Item.First);
         if Item.Second /= No_Index then
            Value := Value + Item.Second_Coefficient * Expressions (Item.Second);
         end if;
         if Slack /= No_Index then
            Value := Value - Answer.Slacks (Slack + 1);
         end if;
         Item.Upper := (if Multiplier > 0.0 then Value elsif Chance (0.5) then Infinite_Limit else Value + 1.0);
         Item.Lower := (if Multiplier < 0.0 then Value elsif Chance (0.5) then -Infinite_Limit else Value - 1.0);
         Answer.Row_Multipliers (Index) := Multiplier;
         Forces (Item.First) := Forces (Item.First) + Item.First_Coefficient * Multiplier;
         if Item.Second /= No_Index then
            Forces (Item.Second) := Forces (Item.Second) + Item.Second_Coefficient * Multiplier;
         end if;
      end Generate_Row;

      procedure Generate_Soft_Rows is
         Multiplier : Long_Float;
      begin
         for Slack in 1 .. Given.Slack_Count loop
            if Slack = 1 then
               Answer.Slacks (Slack) := Uniform (0.1, 1.0);
               Multiplier := Given.Slack_Weight * (1.0 + Answer.Slacks (Slack));
               Answer.Slack_Multipliers (Slack) := 0.0;
            else
               Answer.Slacks (Slack) := 0.0;
               Multiplier := (if Chance (0.7) then 0.0 else Uniform (0.1, 0.9) * Given.Slack_Weight);
               Answer.Slack_Multipliers (Slack) := Multiplier - Given.Slack_Weight;
            end if;
            Generate_Row (Slack, Slack - 1, Multiplier);
         end loop;
      end Generate_Soft_Rows;

      procedure Generate_Input_Limits is
         Is_Active : Boolean;
      begin
         for Input in 1 .. Inputs loop
            Is_Active := Input = 1 or else Chance (0.2);
            Answer.Input_Multipliers (Input) := (if Is_Active then Uniform (0.5, 5.0) else 0.0);
            Given.Input_Lower (Input) := -2.0;
            Given.Input_Upper (Input) := (if Is_Active then Answer.Inputs (Input) else 2.0);
         end loop;
      end Generate_Input_Limits;

      procedure Generate_Gradient is
         Sum : Long_Float;
      begin
         for Input in 1 .. Inputs loop
            Sum := Answer.Input_Multipliers (Input) + Forces (Input - 1);
            for Column in 1 .. Inputs loop
               Sum := Sum + Hessian_Entry (Input, Column) * Answer.Inputs (Column);
            end loop;
            for Form in 1 .. Given.Form_Count loop
               Sum := Sum + Given.Forms (Form, Input) * Forces (Inputs + Form - 1);
            end loop;
            Given.Gradient (Input) := -Sum;
         end loop;
      end Generate_Gradient;

   begin
      Given.Slack_Weight := 100.0;
      Generate_Hessian;
      for Input in 1 .. Inputs loop
         Answer.Inputs (Input) := Uniform (-1.0, 1.0);
         for Form in 1 .. Given.Form_Count loop
            Given.Forms (Form, Input) := Uniform (-1.0, 1.0);
         end loop;
      end loop;
      Evaluate_Expressions;
      Generate_Soft_Rows;
      for Index in Given.Slack_Count + 1 .. Given.Row_Count loop
         Generate_Row
           (Index,
            Slack      => No_Index,
            Multiplier =>
              (if Index = Given.Slack_Count + 1 or else Chance (0.05)
               then (if Chance (0.5) then Uniform (0.5, 5.0) else Uniform (-5.0, -0.5))
               else 0.0));
      end loop;
      Generate_Input_Limits;
      Generate_Gradient;
   end Generate;

end Random_Problems;

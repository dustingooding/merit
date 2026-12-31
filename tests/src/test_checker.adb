with Ada.Numerics.Big_Numbers.Big_Reals; use Ada.Numerics.Big_Numbers.Big_Reals;
with Ada.Numerics.Float_Random;          use Ada.Numerics.Float_Random;
with Interfaces;                         use Interfaces;
with System;
with Checks;                             use Checks;
with Merit.Checker;                      use Merit.Checker;
with Merit.Enclosures;                   use Merit.Enclosures;
with Merit.Problems;                     use Merit.Problems;
with Random_Problems;                    use Random_Problems;

procedure Test_Checker is

   package Conversions is new Float_Conversions (Long_Float);
   use Conversions;

   Claim : constant := 0.05;
   Tight : constant Tolerances := (Move => 1.0E-9, Distance => 1.0E-9);

   function Measure (Given : Problem; Answer : Solution; Curvature_Claim : Factor := Claim) return Measurement is
      Work   : Workspace
        (Given.Input_Count, Given.Input_Count + Given.Form_Count, Given.Input_Count + Given.Slack_Count);
      L      : Matrix (1 .. Given.Input_Count, 1 .. Given.Input_Count);
      Result : Measurement;
   begin
      Check (Given, Answer, Curvature_Claim, Work, L, Result);
      return Result;
   end Measure;

   function Is_Accepted (Given : Problem; Answer : Solution; Limits : Tolerances := Tight) return Boolean is
      Work    : Workspace
        (Given.Input_Count, Given.Input_Count + Given.Form_Count, Given.Input_Count + Given.Slack_Count);
      L       : Matrix (1 .. Given.Input_Count, 1 .. Given.Input_Count);
      Finding : Measurement;
      Result  : Boolean;
   begin
      Verify (Given, Answer, Claim, Limits, Work, L, Finding, Result);
      return Result;
   end Is_Accepted;

   --  minimize u² - 4 u + s + 1/2 s² with u <= 1 and -2 <= u - s: the optimum is u = 1, s = 0.
   Small       : constant Problem :=
     (Input_Count  => 1,
      Form_Count   => 0,
      Slack_Count  => 1,
      Row_Count    => 1,
      Slack_Weight => 1.0,
      Hessian      => [[2.0]],
      Gradient     => [-4.0],
      Input_Lower  => [-1.0],
      Input_Upper  => [1.0],
      Forms        => [1 .. 0 => [1 .. 1 => 0.0]],
      Rows         => [(0, No_Index, 0, 1.0, 0.0, -1.0, -2.0, Infinite_Limit)]);
   Small_Right : constant Solution :=
     (Input_Count       => 1,
      Slack_Count       => 1,
      Row_Count         => 1,
      Inputs            => [1.0],
      Slacks            => [0.0],
      Input_Multipliers => [2.0],
      Slack_Multipliers => [-1.0],
      Row_Multipliers   => [0.0]);

   procedure Test_Known_Solution is
      Result : constant Measurement := Measure (Small, Small_Right, 1.0);
      Wrong  : Solution := Small_Right;
   begin
      Check (Result.Status = Measured, "a small problem can be measured");
      Check (Result.Residual_Squared < 1.0E-20, "the residual of the optimum is almost zero");
      Check (Result.Largest_Move < 1.0E-14, "the optimum moves no limit");
      Check (Result.Curvature in 1.0 - 1.0E-12 .. 1.0, "the curvature is almost the claim");
      Check (Is_Accepted (Result, Tight), "the optimum is accepted");

      Wrong.Inputs := [0.5];
      Wrong.Input_Multipliers := [3.0];
      Check
        (Measure (Small, Wrong).Largest_Move in 0.5 .. 0.5 + 1.0E-12,
         "a limit with a multiplier moves to the point inside the limits");
      Wrong.Inputs := [1.5];
      Wrong.Input_Multipliers := [0.0];
      Check
        (Measure (Small, Wrong).Largest_Move in 0.5 .. 0.5 + 1.0E-12, "a violated limit moves to the point outside it");
      Check
        (Measure (Small, Wrong).Residual_Squared in 1.0 .. 1.0 + 1.0E-12,
         "the residual of a wrong input has the expected value");
   end Test_Known_Solution;

   procedure Test_Curvature_Claim is
   begin
      Check (Measure (Small, Small_Right, 2.5).Curvature <= 1.0, "the curvature is at most the weight of the slacks");
      declare
         Heavy : Problem := Small;
      begin
         Heavy.Slack_Weight := 100.0;
         Check (Measure (Heavy, Small_Right, 2.0 - 1.0E-6).Curvature > 1.99, "a claim just below the eigenvalue holds");
         Check (Measure (Heavy, Small_Right, 2.5).Curvature <= 2.0, "a claim above the eigenvalue fails");
         Check (Measure (Heavy, Small_Right, 1.0E20).Curvature <= 2.0, "a very large claim fails");
         Heavy.Hessian := [[-1.0]];
         Check (Measure (Heavy, Small_Right).Curvature <= -1.0, "a negative eigenvalue gives a negative curvature");
         Check (not Is_Accepted (Heavy, Small_Right), "a problem that is not convex is rejected");
      end;
   end Test_Curvature_Claim;

   procedure Test_Missing_Limit is
      Wrong : Solution := Small_Right;
   begin
      Wrong.Row_Multipliers := [1.0E-6];
      Check
        (Measure (Small, Wrong).Status = Missing_Limit, "a multiplier at an infinite upper limit of a row is found");
      Wrong := Small_Right;
      Wrong.Slack_Multipliers := [1.0E-6];
      Check (Measure (Small, Wrong).Status = Missing_Limit, "a positive multiplier of a slack is found");
      Check (not Is_Accepted (Small, Wrong), "a solution with a missing limit is rejected");
   end Test_Missing_Limit;

   procedure Test_Invalid_Data is
      Given  : Problem := Small;
      Answer : Solution := Small_Right;
      Limits : Tolerances := Tight;

      type Patterns is array (Positive range <>) of Unsigned_64;
      Infinity : constant Unsigned_64 := 16#7FF0_0000_0000_0000#;
      Invalid  : constant Patterns :=
        [Infinity,
         Infinity + 2 ** 63,           --  Negative infinity
         16#7FF8_0000_0000_0000#,      --  Not a number
         Unsigned_64'Last,             --  Not a number, negative
         16#4630_0000_0000_0001#,      --  The first number above 2 ** 100
         16#7FEF_FFFF_FFFF_FFFF#];     --  The largest finite number

      procedure Try_Rejection (Target : System.Address; Name : String) is
         Bits     : Unsigned_64
         with Import, Volatile, Address => Target;
         Original : constant Unsigned_64 := Bits;
      begin
         for Pattern of Invalid loop
            Bits := Pattern;
            Check
              (not Is_Accepted (Given, Answer, Limits), "a solution is rejected with invalid bits in " & Name);
         end loop;
         Bits := Original;
      end Try_Rejection;

      procedure Try (Target : System.Address; Name : String) is
         Bits     : Unsigned_64
         with Import, Volatile, Address => Target;
         Original : constant Unsigned_64 := Bits;
      begin
         for Pattern of Invalid loop
            Bits := Pattern;
            Check (Measure (Given, Answer).Status = Invalid_Data, "invalid bits are found in " & Name);
         end loop;
         Bits := Original;
         Try_Rejection (Target, Name);
      end Try;

      procedure Try_Indexes (First, Second, Slack : Integer; Name : String) is
         Wrong : Problem := Small;
      begin
         Wrong.Rows (1).First := First;
         Wrong.Rows (1).Second := Second;
         Wrong.Rows (1).Slack := Slack;
         Check (Measure (Wrong, Small_Right).Status = Invalid_Data, "the check finds " & Name);
      end Try_Indexes;
   begin
      Try (Given.Slack_Weight'Address, "the slack weight");
      Try (Given.Hessian (1, 1)'Address, "the Hessian");
      Try (Given.Gradient (1)'Address, "the gradient");
      Try (Given.Input_Lower (1)'Address, "a lower limit of an input");
      Try (Given.Input_Upper (1)'Address, "an upper limit of an input");
      Try (Given.Rows (1).First_Coefficient'Address, "the first coefficient of a row");
      Try (Given.Rows (1).Second_Coefficient'Address, "the second coefficient of a row");
      Try (Given.Rows (1).Slack_Coefficient'Address, "the slack coefficient of a row");
      Try (Given.Rows (1).Lower'Address, "a lower limit of a row");
      Try (Given.Rows (1).Upper'Address, "an upper limit of a row");
      Try (Answer.Inputs (1)'Address, "an input");
      Try (Answer.Slacks (1)'Address, "a slack");
      Try (Answer.Input_Multipliers (1)'Address, "a multiplier of an input");
      Try (Answer.Slack_Multipliers (1)'Address, "a multiplier of a slack");
      Try (Answer.Row_Multipliers (1)'Address, "a multiplier of a row");
      Try_Rejection (Limits.Move'Address, "the tolerance of the moves");
      Try_Rejection (Limits.Distance'Address, "the tolerance of the distance");
      Check (Is_Accepted (Given, Answer, Limits), "the solution is accepted again without invalid bits");

      Try_Indexes (1, No_Index, 0, "a first expression above the range");
      Try_Indexes (No_Index, No_Index, 0, "a row without a first expression");
      Try_Indexes (Integer'First, No_Index, 0, "the smallest first expression");
      Try_Indexes (0, 1, 0, "a second expression above the range");
      Try_Indexes (0, -2, 0, "a second expression below the range");
      Try_Indexes (0, No_Index, Integer'Last, "a slack above the range");
      Try_Indexes (0, No_Index, -2, "a slack below the range");
   end Test_Invalid_Data;

   procedure Test_Large_Numbers is
      Given  : Problem := Small;
      Answer : Solution := Small_Right;
   begin
      Given.Hessian := [[Largest_Factor]];
      Answer.Inputs := [Largest_Factor];
      Check (Measure (Given, Answer).Status = Too_Large, "a residual that is too large is found");
      Check (not Is_Accepted (Given, Answer), "a solution with a residual that is too large is rejected");
   end Test_Large_Numbers;

   procedure Test_Tolerances is
      Reference : constant Measurement := (Measured, Residual_Squared => 4.0, Largest_Move => 1.0, Curvature => 2.0);
      Changed      : Measurement := Reference;
   begin
      --  The distance is sqrt (4) / 2 = 1.
      Check (Is_Accepted (Reference, (Move => 1.0, Distance => 1.0 + 1.0E-12)), "values at the limits are accepted");
      Check (not Is_Accepted (Reference, (Move => 1.0, Distance => 0.999)), "a distance above its limit is rejected");
      Check (not Is_Accepted (Reference, (Move => 0.999, Distance => 2.0)), "a move above its limit is rejected");
      Check (not Is_Accepted (Reference, (Move => 1.0, Distance => -2.0)), "a negative tolerance is rejected");
      Changed.Curvature := -2.0;
      Check (not Is_Accepted (Changed, (Move => 1.0, Distance => 2.0)), "a negative curvature is rejected");
      Changed.Curvature := 0.0;
      Check (not Is_Accepted (Changed, (Move => 1.0, Distance => 2.0)), "a curvature of zero is rejected");
      for Status in Invalid_Data .. Outcome'Last loop
         Changed := Reference;
         Changed.Status := Status;
         Check
           (not Is_Accepted (Changed, (Move => 2.0, Distance => 2.0)), "the outcome " & Status'Image & " is rejected");
      end loop;
   end Test_Tolerances;

   Source : Generator;

   procedure Test_Random_Optimum (Inputs, Forms, Slacks, Rows : Size; Name : String) is
      Given  : Problem (Inputs, Forms, Slacks, Rows);
      Answer : Solution (Inputs, Slacks, Rows);
      Active : constant Positive := Slacks + 1;  --  The row that Random_Problems makes active

      procedure Reject (Wrong : Solution; Change : String) is
      begin
         Check (not Is_Accepted (Given, Wrong), Change & " is rejected in " & Name);
      end Reject;

      procedure Reject (Wrong : Problem; Change : String) is
      begin
         Check (not Is_Accepted (Wrong, Answer), Change & " is rejected in " & Name);
      end Reject;

      Input : Positive;
   begin
      Generate (Source, Given, Answer);
      Check (Is_Accepted (Given, Answer), "the optimum is accepted in " & Name);
      Input := 1 + Integer (Float'Floor (Random (Source) * 0.999 * Float (Inputs)));

      declare
         Wrong : Solution := Answer;
      begin
         Wrong.Inputs (Input) := @ + 1.0E-6;
         Reject (Wrong, "a changed input");
         Wrong := Answer;
         Wrong.Slacks (1) := @ - 1.0E-6;
         Reject (Wrong, "a changed slack");
         Wrong := Answer;
         Wrong.Row_Multipliers (Active) := @ * 1.000_001;
         Reject (Wrong, "a changed multiplier of a row");
         Wrong := Answer;
         Wrong.Row_Multipliers (Active) := -@;
         Reject (Wrong, "a multiplier of a row with the wrong sign");
         Wrong := Answer;
         Wrong.Input_Multipliers (1) := -@;
         Reject (Wrong, "a multiplier of an input with the wrong sign");
         Wrong := Answer;
         Wrong.Input_Multipliers (1) := 0.0;
         Reject (Wrong, "a multiplier of an input that is absent");
      end;
      declare
         Wrong : Problem := Given;
      begin
         Wrong.Input_Upper (1) := @ - 1.0E-6;
         Reject (Wrong, "a tighter limit of an input");
         Wrong := Given;
         Wrong.Input_Upper (1) := @ + 1.0E-6;
         Reject (Wrong, "a wider limit of an active input");
         Wrong := Given;
         Wrong.Rows (1).Upper := @ + 1.0E-6;
         Reject (Wrong, "a wider limit of a soft row");
         Wrong := Given;
         Wrong.Gradient (Input) := @ + 1.0E-6;
         Reject (Wrong, "a changed gradient");
         Wrong := Given;
         Wrong.Slack_Weight := @ + 1.0E-6;
         Reject (Wrong, "a changed slack weight");
      end;
   end Test_Random_Optimum;

   --  Compares the measured values with a calculation in rational arithmetic that builds the matrix of the rows.
   procedure Test_Against_Exact_Values (Round : Positive) is
      Inputs : constant := 4;
      Forms  : constant := 3;
      Slacks : constant := 2;
      Rows   : constant := 7;

      Given  : Problem (Inputs, Forms, Slacks, Rows);
      Answer : Solution (Inputs, Slacks, Rows);
      Result : Measurement;

      type Exact_Vector is array (Positive range <>) of Valid_Big_Real;
      type Exact_Matrix is array (Positive range <>, Positive range <>) of Valid_Big_Real;

      Row_Matrix : Exact_Matrix (1 .. Rows, 1 .. Inputs + Slacks) := [others => [others => To_Real (0)]];
      Residual   : Exact_Vector (1 .. Inputs + Slacks);
      Squared    : Valid_Big_Real := To_Real (0);
      Move       : Valid_Big_Real := To_Real (0);

      function Noise return Long_Float
      is (Long_Float (Random (Source)) - 0.5);

      procedure Add_Expression (Row : Positive; Expression : Integer; Coefficient : Long_Float) is
      begin
         if Expression = No_Index then
            return;
         elsif Expression < Inputs then
            Row_Matrix (Row, Expression + 1) := @ + To_Big_Real (Coefficient);
         else
            for Input in 1 .. Inputs loop
               Row_Matrix (Row, Input) :=
                 @ + To_Big_Real (Coefficient) * To_Big_Real (Given.Forms (Expression - Inputs + 1, Input));
            end loop;
         end if;
      end Add_Expression;

      procedure Include_Moves (Value : Valid_Big_Real; Multiplier, Lower, Upper : Long_Float) is
      begin
         if Upper < Infinite_Limit and then (Multiplier > 0.0 or else Value > To_Big_Real (Upper)) then
            Move := Max (Move, abs (Value - To_Big_Real (Upper)));
         end if;
         if Lower > -Infinite_Limit and then (Multiplier < 0.0 or else Value < To_Big_Real (Lower)) then
            Move := Max (Move, abs (Value - To_Big_Real (Lower)));
         end if;
      end Include_Moves;

      function Exact_Variable (Index : Positive) return Valid_Big_Real
      is (To_Big_Real (if Index <= Inputs then Answer.Inputs (Index) else Answer.Slacks (Index - Inputs)));
   begin
      Generate (Source, Given, Answer);
      for Input of Answer.Inputs loop
         Input := @ + Noise;
      end loop;
      for Slack of Answer.Slacks loop
         Slack := @ + Noise;
      end loop;
      for Multiplier of Answer.Row_Multipliers loop
         Multiplier := @ * (1.0 + Noise);
      end loop;
      Result := Measure (Given, Answer);

      for Row in 1 .. Rows loop
         Add_Expression (Row, Given.Rows (Row).First, Given.Rows (Row).First_Coefficient);
         Add_Expression (Row, Given.Rows (Row).Second, Given.Rows (Row).Second_Coefficient);
         if Given.Rows (Row).Slack /= No_Index then
            Row_Matrix (Row, Inputs + Given.Rows (Row).Slack + 1) := To_Big_Real (Given.Rows (Row).Slack_Coefficient);
         end if;
      end loop;

      for Input in 1 .. Inputs loop
         Residual (Input) := To_Big_Real (Given.Gradient (Input)) + To_Big_Real (Answer.Input_Multipliers (Input));
         for Column in 1 .. Inputs loop
            Residual (Input) :=
              @
              + To_Big_Real (Given.Hessian (Integer'Max (Input, Column), Integer'Min (Input, Column)))
                * To_Big_Real (Answer.Inputs (Column));
         end loop;
      end loop;
      for Slack in 1 .. Slacks loop
         Residual (Inputs + Slack) :=
           To_Big_Real (Given.Slack_Weight) * (To_Real (1) + To_Big_Real (Answer.Slacks (Slack)))
           + To_Big_Real (Answer.Slack_Multipliers (Slack));
      end loop;
      for Variable in Residual'Range loop
         for Row in 1 .. Rows loop
            Residual (Variable) := @ + Row_Matrix (Row, Variable) * To_Big_Real (Answer.Row_Multipliers (Row));
         end loop;
         Squared := @ + Residual (Variable) * Residual (Variable);
      end loop;

      for Input in 1 .. Inputs loop
         Include_Moves
           (Exact_Variable (Input),
            Answer.Input_Multipliers (Input),
            Given.Input_Lower (Input),
            Given.Input_Upper (Input));
      end loop;
      for Slack in 1 .. Slacks loop
         Include_Moves (Exact_Variable (Inputs + Slack), Answer.Slack_Multipliers (Slack), 0.0, Infinite_Limit);
      end loop;
      for Row in 1 .. Rows loop
         declare
            Value : Valid_Big_Real := To_Real (0);
         begin
            for Variable in Residual'Range loop
               Value := @ + Row_Matrix (Row, Variable) * Exact_Variable (Variable);
            end loop;
            Include_Moves (Value, Answer.Row_Multipliers (Row), Given.Rows (Row).Lower, Given.Rows (Row).Upper);
         end;
      end loop;

      Check (Result.Status = Measured, "a wrong solution can be measured in round" & Round'Image);
      Check
        (To_Big_Real (Result.Residual_Squared) >= Squared
         and then To_Big_Real (Result.Residual_Squared * (1.0 - 1.0E-12)) <= Squared,
         "the residual is slightly above the exact value in round" & Round'Image);
      Check
        (To_Big_Real (Result.Largest_Move) >= Move and then To_Big_Real (Result.Largest_Move - 1.0E-12) <= Move,
         "the move is slightly above the exact value in round" & Round'Image);
      Check
        (Result.Curvature in Claim - 1.0E-12 .. Claim,
         "the curvature is slightly below the claim in round" & Round'Image);
   end Test_Against_Exact_Values;

begin
   Reset (Source, Initiator => 1);
   Test_Known_Solution;
   Test_Curvature_Claim;
   Test_Missing_Limit;
   Test_Invalid_Data;
   Test_Large_Numbers;
   Test_Tolerances;
   for Round in 1 .. 200 loop
      Test_Random_Optimum (6, 4, 3, 20, "small random problem" & Round'Image);
      Test_Against_Exact_Values (Round);
   end loop;
   for Round in 1 .. 20 loop
      Test_Random_Optimum (60, 91, 60, 1_000, "large random problem" & Round'Image);
   end loop;
   Report;
end Test_Checker;

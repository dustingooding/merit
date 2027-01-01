with Ada.Numerics.Float_Random; use Ada.Numerics.Float_Random;
with Interfaces;                use Interfaces;
with System;
with Checks;                    use Checks;
with Merit.Enclosures;          use Merit.Enclosures;
with Merit.Problems;            use Merit.Problems;
with Merit.Solver;              use Merit.Solver;
with Random_Problems;           use Random_Problems;
with Solving;                   use Solving;

procedure Test_Solver is

   Infinite : constant := Infinite_Limit;

   function Is_Near (Left, Right : Vector; Distance : Long_Float) return Boolean
   is (for all Offset in 0 .. Left'Length - 1 =>
         abs (Left (Left'First + Offset) - Right (Right'First + Offset)) <= Distance);

   function Is_Near (Left, Right : Solution; Distance : Long_Float := 1.0E-9) return Boolean
   is (Is_Near (Left.Inputs, Right.Inputs, Distance)
       and then Is_Near (Left.Slacks, Right.Slacks, Distance)
       and then Is_Near (Left.Input_Multipliers, Right.Input_Multipliers, Distance)
       and then Is_Near (Left.Slack_Multipliers, Right.Slack_Multipliers, Distance)
       and then Is_Near (Left.Row_Multipliers, Right.Row_Multipliers, Distance));

   --  Solves the problem from a cold start, then from its solution.
   procedure Expect_Solution (Given : Problem; Expected : Solution; Name : String) is
      Answer : Solution := Cold_Start (Given);
      Result : Outcome_Report;
   begin
      Solve (Given, Answer, Result);
      Check (Result.Status = Solved, Name & ": solved, but was " & Result.Status'Image);
      Check (Result.Accepted, Name & ": the checker accepts the solution");
      Check (Is_Near (Answer, Expected), Name & ": the solution is the expected one");
      Solve (Given, Answer, Result);
      Check (Result.Status = Solved and then Result.Iterations = 1, Name & ": a start at the solution needs one step");
      Check (Is_Near (Answer, Expected), Name & ": the solution from the warm start is the expected one");
   end Expect_Solution;

   procedure Expect_Status (Given : Problem; Expected : Outcome; Name : String) is
      Answer : Solution := Cold_Start (Given);
      Result : Outcome_Report;
   begin
      Solve (Given, Answer, Result);
      Check (Result.Status = Expected, Name & ": the status is " & Expected'Image & ", but was " & Result.Status'Image);
      Check (not Result.Accepted, Name & ": the checker rejects the answer");
   end Expect_Status;

   --  One input: minimize u² - 4 u. The optimum without limits is u = 2.
   function One_Input (Lower, Upper : Factor) return Problem
   is (Input_Count  => 1,
       Form_Count   => 0,
       Slack_Count  => 0,
       Row_Count    => 0,
       Slack_Weight => 1.0,
       Hessian      => [[2.0]],
       Gradient     => [-4.0],
       Input_Lower  => [Lower],
       Input_Upper  => [Upper],
       Forms        => [1 .. 0 => [1 .. 1 => 0.0]],
       Rows         => [1 .. 0 => <>]);

   function One_Input_Solution (Input, Multiplier : Factor) return Solution
   is (Input_Count       => 1,
       Slack_Count       => 0,
       Row_Count         => 0,
       Inputs            => [Input],
       Slacks            => [],
       Input_Multipliers => [Multiplier],
       Slack_Multipliers => [],
       Row_Multipliers   => []);

   procedure Test_One_Input is
   begin
      Expect_Solution (One_Input (-Infinite, Infinite), One_Input_Solution (2.0, 0.0), "one free input");
      Expect_Solution (One_Input (0.0, 3.0), One_Input_Solution (2.0, 0.0), "one input between its limits");
      Expect_Solution (One_Input (0.0, 1.0), One_Input_Solution (1.0, 2.0), "one input at its upper limit");
      Expect_Solution (One_Input (3.0, 4.0), One_Input_Solution (3.0, -2.0), "one input at its lower limit");
      Expect_Solution (One_Input (1.0, 1.0), One_Input_Solution (1.0, 2.0), "one fixed input");
      Expect_Solution (One_Input (3.0, 3.0), One_Input_Solution (3.0, -2.0), "one input fixed at a larger value");
   end Test_One_Input;

   --  One input with the soft limit u - s <= 0
   procedure Test_Soft_Limit is
      function Soft (Weight : Factor) return Problem
      is (Input_Count  => 1,
          Form_Count   => 0,
          Slack_Count  => 1,
          Row_Count    => 1,
          Slack_Weight => Weight,
          Hessian      => [[2.0]],
          Gradient     => [-4.0],
          Input_Lower  => [-Infinite],
          Input_Upper  => [Infinite],
          Forms        => [1 .. 0 => [1 .. 1 => 0.0]],
          Rows         => [(0, No_Index, 0, 1.0, 0.0, -1.0, -Infinite, 0.0)]);
   begin
      Expect_Solution (Soft (1.0), (1, 1, 1, [1.0], [1.0], [0.0], [0.0], [2.0]), "a slack above zero");
      Expect_Solution (Soft (10.0), (1, 1, 1, [0.0], [0.0], [0.0], [-6.0], [4.0]), "a slack at zero");
   end Test_Soft_Limit;

   --  Two inputs: the optimum without limits is (1, 1).
   function Two_Inputs (First_Upper : Factor; Rows : Row_Vector) return Problem
   is (Input_Count  => 2,
       Form_Count   => 1,
       Slack_Count  => 0,
       Row_Count    => Rows'Length,
       Slack_Weight => 1.0,
       Hessian      => [[2.0, 0.0], [1.0, 2.0]],
       Gradient     => [-3.0, -3.0],
       Input_Lower  => [-10.0, -10.0],
       Input_Upper  => [First_Upper, 10.0],
       Forms        => [[1.0, 1.0]],
       Rows         => Rows);

   --  u_1 + u_2 <= 1, as two inputs and as a form
   Sum_Of_Inputs : constant Row := (0, 1, No_Index, 1.0, 1.0, 0.0, -Infinite, 1.0);
   Form_Of_Sum   : constant Row := (2, No_Index, No_Index, 1.0, 0.0, 0.0, -Infinite, 1.0);
   Scaled_Form   : constant Row := (2, 2, No_Index, -1000.0, -1000.0, 0.0, -2000.0, Infinite);

   procedure Test_Two_Inputs is
   begin
      Expect_Solution
        (Two_Inputs (10.0, [1 .. 0 => <>]), (2, 0, 0, [1.0, 1.0], [], [0.0, 0.0], [], []), "two inputs without rows");
      for Item of Row_Vector'[Sum_Of_Inputs, Form_Of_Sum] loop
         Expect_Solution
           (Two_Inputs (10.0, [Item]), (2, 0, 1, [0.5, 0.5], [], [0.0, 0.0], [], [1.5]), "two inputs at one limit");
         Expect_Solution
           (Two_Inputs (0.25, [Item]), (2, 0, 1, [0.25, 0.75], [], [0.5, 0.0], [], [1.25]), "two inputs at two limits");
      end loop;
      Expect_Solution
        (Two_Inputs (10.0, [Scaled_Form]),
         (2, 0, 1, [0.5, 0.5], [], [0.0, 0.0], [], [-0.75E-3]),
         "a lower limit of a row with large coefficients");
   end Test_Two_Inputs;

   procedure Test_Equal_Rows is
      Given  : constant Problem := Two_Inputs (10.0, [Sum_Of_Inputs, Form_Of_Sum, Scaled_Form, Sum_Of_Inputs]);
      Answer : Solution := Cold_Start (Given);
      Result : Outcome_Report;
   begin
      Solve (Given, Answer, Result);
      Check (Result.Status = Solved and then Result.Accepted, "a problem with equal rows is solved");
      Answer.Row_Multipliers := [1.0, 2.0, -3.0, 4.0];
      Solve (Given, Answer, Result);
      Check (Result.Status = Solved and then Result.Accepted, "a start with equal rows is solved");
      Check (Is_Near (Answer.Inputs, [0.5, 0.5], 1.0E-9), "equal rows do not change the solution");
   end Test_Equal_Rows;

   procedure Test_Contradictions is
      At_Least_Two : constant Row := (2, No_Index, No_Index, 1.0, 0.0, 0.0, 2.0, Infinite);
      No_Direction : Row := (0, 0, No_Index, 1.0, -1.0, 0.0, 1.0, 2.0);
   begin
      Expect_Status (One_Input (1.0, 0.0), Infeasible, "a lower limit above the upper limit of an input");
      Expect_Status
        (Two_Inputs (10.0, [(Sum_Of_Inputs with delta Lower => 1.5)]),
         Infeasible,
         "a lower limit above the upper limit of a row");
      Expect_Status (Two_Inputs (10.0, [Sum_Of_Inputs, At_Least_Two]), Infeasible, "two contradicting rows");
      Expect_Status
        (Two_Inputs (0.0, [(1, No_Index, No_Index, 1.0, 0.0, 0.0, -Infinite, 0.0), At_Least_Two]),
         Infeasible,
         "three contradicting limits");
      Expect_Status
        (Two_Inputs (10.0, [No_Direction]), Infeasible, "a row of length zero that does not permit zero");
      No_Direction.Lower := -1.0;
      Expect_Solution
        (Two_Inputs (10.0, [No_Direction]),
         (2, 0, 1, [1.0, 1.0], [], [0.0, 0.0], [], [0.0]),
         "a row of length zero that permits zero");
   end Test_Contradictions;

   procedure Test_Not_Convex is
      Given : Problem := Two_Inputs (10.0, [Sum_Of_Inputs]);
   begin
      Given.Hessian (1, 1) := 0.5;
      Expect_Status (Given, Not_Convex, "a singular Hessian");
      Given.Hessian (1, 1) := 0.0;
      Expect_Status (Given, Not_Convex, "a zero on the diagonal of the Hessian");
      Given.Hessian := [[-1.0, 0.0], [0.0, -1.0]];
      Expect_Status (Given, Not_Convex, "a negative Hessian");
      Given := Two_Inputs (10.0, [Sum_Of_Inputs]);
      Given.Slack_Weight := 0.0;
      Expect_Status (Given, Not_Convex, "a slack weight of zero");
   end Test_Not_Convex;

   --  A soft limit, a form, and limits on both sides
   Mixed : constant Problem :=
     (Input_Count  => 2,
      Form_Count   => 1,
      Slack_Count  => 1,
      Row_Count    => 2,
      Slack_Weight => 1.0,
      Hessian      => [[2.0, 0.0], [1.0, 2.0]],
      Gradient     => [-3.0, -3.0],
      Input_Lower  => [-10.0, -10.0],
      Input_Upper  => [0.25, 10.0],
      Forms        => [[1.0, 1.0]],
      Rows         => [(2, No_Index, 0, 1.0, 0.0, -1.0, -5.0, 0.5), (0, 1, No_Index, 1.0, -1.0, 0.0, -0.25, 5.0)]);

   type Patterns is array (Positive range <>) of Unsigned_64;
   Infinity         : constant Unsigned_64 := 16#7FF0_0000_0000_0000#;
   Invalid          : constant Patterns :=
     [Infinity, Infinity + 2 ** 63, 16#7FF8_0000_0000_0000#, Unsigned_64'Last, 16#4630_0000_0000_0001#];
   Largest          : constant Unsigned_64 := 16#4630_0000_0000_0000#;
   Extreme          : constant Patterns :=
     [Largest,                      --  2 ** 100
      Largest + 2 ** 63,
      16#45E0_0000_0000_0000#,      --  2 ** 95
      16#39B0_0000_0000_0000#,      --  2 ** -100
      16#0000_0000_0000_0001#,      --  The smallest positive number
      0];

   --  Writes each pattern to each number of the problem.
   procedure For_Each_Number
     (Given : in out Problem; Values : Patterns; Try : not null access procedure (Name : String))
   is
      procedure Replace (Target : System.Address; Name : String) is
         Bits     : Unsigned_64
         with Import, Volatile, Address => Target;
         Original : constant Unsigned_64 := Bits;
      begin
         for Pattern of Values loop
            Bits := Pattern;
            Try (Name & Pattern'Image);
         end loop;
         Bits := Original;
      end Replace;
   begin
      Replace (Given.Slack_Weight'Address, "the slack weight");
      for Input in 1 .. Given.Input_Count loop
         Replace (Given.Gradient (Input)'Address, "the gradient");
         Replace (Given.Input_Lower (Input)'Address, "a lower limit of an input");
         Replace (Given.Input_Upper (Input)'Address, "an upper limit of an input");
         for Column in 1 .. Input loop
            Replace (Given.Hessian (Input, Column)'Address, "the Hessian");
         end loop;
         for Form in 1 .. Given.Form_Count loop
            Replace (Given.Forms (Form, Input)'Address, "a form");
         end loop;
      end loop;
      for Item of Given.Rows loop
         Replace (Item.First_Coefficient'Address, "the first coefficient");
         Replace (Item.Second_Coefficient'Address, "the second coefficient");
         Replace (Item.Slack_Coefficient'Address, "the slack coefficient");
         Replace (Item.Lower'Address, "a lower limit of a row");
         Replace (Item.Upper'Address, "an upper limit of a row");
      end loop;
   end For_Each_Number;

   procedure Test_Invalid_Data is
      Given    : Problem := Mixed;
      Expected : Solution := Cold_Start (Mixed);
      Result   : Outcome_Report;

      procedure Expect_Invalid (Name : String) is
         Answer : Solution := Expected;
      begin
         Solve (Given, Answer, Result);
         Check (Result.Status = Invalid_Data, "invalid bits are found in " & Name);
         Check (Result.Iterations = 0, "no iteration with invalid bits in " & Name);
         Check (Answer = Cold_Start (Given), "the answer is zero with invalid bits in " & Name);
      end Expect_Invalid;

      procedure Test_Invalid_Start is
         Answer : Solution := Expected;

         procedure Expect_Cold_Start (Target : System.Address) is
            Bits : Unsigned_64
            with Import, Volatile, Address => Target;
         begin
            for Pattern of Invalid loop
               Answer := Expected;
               Bits := Pattern;
               Solve (Given, Answer, Result);
               Check (Result.Status = Solved and then Answer = Expected, "invalid bits in the start give a cold start");
            end loop;
         end Expect_Cold_Start;
      begin
         Expect_Cold_Start (Answer.Inputs (1)'Address);
         Expect_Cold_Start (Answer.Slacks (1)'Address);
         Expect_Cold_Start (Answer.Input_Multipliers (2)'Address);
         Expect_Cold_Start (Answer.Slack_Multipliers (1)'Address);
         Expect_Cold_Start (Answer.Row_Multipliers (2)'Address);
      end Test_Invalid_Start;
   begin
      Solve (Given, Expected, Result);
      Check (Result.Status = Solved and then Result.Accepted, "the mixed problem is solved");
      For_Each_Number (Given, Invalid, Expect_Invalid'Access);
      Test_Invalid_Start;

      Given.Rows (1).First := 3;
      Expect_Invalid ("the first index");
      Given.Rows (1) := (Mixed.Rows (1) with delta Second => 3);
      Expect_Invalid ("the second index");
      Given.Rows (1) := (Mixed.Rows (1) with delta Slack => -2);
      Expect_Invalid ("the slack index");
   end Test_Invalid_Data;

   procedure Test_Limits_Of_Solver is
      Result : Outcome_Report;

      procedure Try (Limits : Solver_Limits; Expected : Outcome; Name : String) is
         Answer : Solution := Cold_Start (Mixed);
      begin
         Solve (Mixed, Answer, Result, Limits);
         Check (Result.Status = Expected, Name);
      end Try;

      Limits : Solver_Limits := Default_Limits;
      Bits   : Unsigned_64
      with Import, Volatile, Address => Limits.Violation'Address;
   begin
      Try ((0, 1.0E-7), Iteration_Limit, "no iteration is permitted");
      Check (Result.Iterations = 0, "the solver does no iteration if none is permitted");
      Try ((1, 1.0E-7), Iteration_Limit, "one iteration is not sufficient");
      Try ((1000, -1.0E-7), Invalid_Data, "a negative violation is not valid");
      for Pattern of Invalid loop
         Bits := Pattern;
         Try (Limits, Invalid_Data, "invalid bits are found in the violation");
      end loop;
   end Test_Limits_Of_Solver;

   --  No status is expected, but Solve checks the properties of each result.
   procedure Test_Extreme_Values is
      Given : Problem := Mixed;

      procedure Try (Name : String) is
         Answer : Solution := Cold_Start (Given);
         Result : Outcome_Report;
      begin
         for Start in 1 .. 2 loop
            Solve (Given, Answer, Result);
            Check (Result.Status /= Invalid_Data, "a number of extreme size is valid in " & Name);
         end loop;
      end Try;

      Answer : Solution := Cold_Start (Mixed);
      Result : Outcome_Report;
   begin
      For_Each_Number (Given, Extreme, Try'Access);
      for Size of Vector'[Largest_Factor, 1.0E20, 1.0E-30] loop
         Answer.Input_Multipliers := [Size, -Size];
         Answer.Slack_Multipliers := [-Size];
         Answer.Row_Multipliers := [Size, -Size];
         Solve (Mixed, Answer, Result);
         Check (Result.Status = Solved and then Result.Accepted, "a start with multipliers of extreme size is solved");
      end loop;
      Given := Mixed;
      Given.Hessian := [[Largest_Factor, 0.0], [0.0, Largest_Factor]];
      Given.Gradient := [Largest_Factor, -Largest_Factor];
      Given.Forms := [[Largest_Factor, Largest_Factor]];
      Try ("the complete problem");
   end Test_Extreme_Values;

   --  The solver must not replace a value that is too large by the largest number.
   procedure Test_Too_Large_Values is
      Given : Problem := One_Input (-Infinite, Infinite);
   begin
      Given.Hessian := [[2.0 ** (-20)]];
      Given.Gradient := [Largest_Factor];
      Expect_Status (Given, Too_Large, "a gradient that is too large for the Hessian");
      --  The row needs the slack 2 ** 110.
      Expect_Status
        ((Input_Count  => 1,
          Form_Count   => 0,
          Slack_Count  => 1,
          Row_Count    => 1,
          Slack_Weight => 2.0 ** (-40),
          Hessian      => [[2.0]],
          Gradient     => [0.0],
          Input_Lower  => [-1.0],
          Input_Upper  => [1.0],
          Forms        => [1 .. 0 => [1 .. 1 => 0.0]],
          Rows         => [(0, No_Index, 0, 0.0, 0.0, 2.0 ** (-20), 2.0 ** 90, Infinite)]),
         Too_Large,
         "a slack that is too large");
   end Test_Too_Large_Values;

   --  Rows that are the difference of two almost equal forms
   procedure Test_Cancellation is
      function Difference (Forms : Matrix; Item : Row) return Problem
      is (Input_Count  => 2,
          Form_Count   => 2,
          Slack_Count  => 0,
          Row_Count    => 1,
          Slack_Weight => 1.0,
          Hessian      => [[2.0, 0.0], [0.0, 2.0]],
          Gradient     => [-2.0, -2.0],
          Input_Lower  => [-10.0, -10.0],
          Input_Upper  => [10.0, 10.0],
          Forms        => Forms,
          Rows         => [Item]);

      Given  : constant Problem :=
        Difference ([[1.0, 1.0], [1.0, 1.0 + 1.0E-9]], (3, 2, No_Index, 1.0E6, -1.0E6, 0.0, -Infinite, 0.5E-3));
      Answer : Solution := Cold_Start (Given);
      Result : Outcome_Report;
   begin
      Solve (Given, Answer, Result);
      Check (Result.Status = Solved, "a row with a short direction is solved");
      Check (Is_Near (Answer.Inputs, [1.0, 0.5], 1.0E-3), "a row with a short direction limits the input");
      Expect_Status
        (Difference ([[0.1, 0.7], [0.3, 2.1]], (2, 3, No_Index, 3.0, -1.0, 0.0, 1.0, 2.0)),
         Infeasible,
         "a direction that is only rounding error");
   end Test_Cancellation;

   --  The rounding error at the limit is larger than the permitted violation.
   procedure Test_Large_Limit is
      Limit  : constant := 1.0E12 / 3.0;
      Given  : Problem := One_Input (-Infinite, Limit);
      Answer : Solution := Cold_Start (Given);
      Result : Outcome_Report;
   begin
      Given.Hessian := [[0.3]];
      Given.Gradient := [-1.0E12];
      Solve (Given, Answer, Result, (100, 0.0));
      Check (Result.Status = Solved, "a rounding error at an active limit is not a violation");
      Check (Is_Near (Answer.Inputs, [Limit], 1.0E-2), "the input is at its large limit");
   end Test_Large_Limit;

   procedure Test_Empty_Problem is
      Given : constant Problem :=
        (Input_Count  => 0,
         Form_Count   => 0,
         Slack_Count  => 0,
         Row_Count    => 0,
         Slack_Weight => 1.0,
         Hessian      => [1 .. 0 => [1 .. 0 => 0.0]],
         Gradient     => [],
         Input_Lower  => [],
         Input_Upper  => [],
         Forms        => [1 .. 0 => [1 .. 0 => 0.0]],
         Rows         => [1 .. 0 => <>]);
   begin
      Expect_Solution (Given, Cold_Start (Given), "a problem without variables");
   end Test_Empty_Problem;

   Source : Generator;

   procedure Test_Random_Problems (Inputs, Forms, Slacks, Rows : Size) is
      Given    : Problem (Inputs, Forms, Slacks, Rows);
      Expected : Solution (Inputs, Slacks, Rows);
      Before   : Solution (Inputs, Slacks, Rows);
      Result   : Outcome_Report;

      Answer   : Solution (Inputs, Slacks, Rows);

      procedure Try (Start : Solution; Name : String; Is_Known : Boolean := True) is
      begin
         Answer := Start;
         Solve (Given, Answer, Result);
         Check
           (Result.Status = Solved and then Result.Accepted,
            Name & " solves a random problem with" & Inputs'Image & " inputs: " & Result.Status'Image);
         if Is_Known then
            Check (Is_Near (Answer.Inputs, Expected.Inputs, 1.0E-4), Name & " gives the known solution");
         end if;
      end Try;

      function Random_Start return Solution is
         Start : Solution := Cold_Start (Given);

         procedure Fill (Items : in out Vector) is
         begin
            for Item of Items loop
               if Random (Source) < 0.3 then
                  Item := 100.0 * Long_Float (Random (Source)) - 50.0;
               end if;
            end loop;
         end Fill;
      begin
         Fill (Start.Input_Multipliers);
         Fill (Start.Slack_Multipliers);
         Fill (Start.Row_Multipliers);
         return Start;
      end Random_Start;
   begin
      Generate (Source, Given, Before);
      for Repetition in 1 .. 20 loop
         Generate (Source, Given, Expected);
         Try (Cold_Start (Given), "a cold start");
         Try (Answer, "a start at the solution");
         Check (Result.Iterations = 1, "a start at the solution of a random problem needs one iteration");
         --  The active limits of the generator can depend on each other.
         Try (Expected, "a start at the known solution");
         Try (Before, "a start at the solution of another problem");
         Try (Random_Start, "a random start");
         Before := Expected;

         for Input in 1 .. Inputs loop
            if Input mod 2 = 0 then
               Given.Input_Lower (Input) := Expected.Inputs (Input);
               Given.Input_Upper (Input) := Expected.Inputs (Input);
            end if;
         end loop;
         Try (Random_Start, "a start with fixed inputs");
         for Index in 2 .. Rows loop
            if Index mod 2 = 0 then
               Given.Rows (Index) := Given.Rows (Index - 1);
            end if;
         end loop;
         Try (Random_Start, "a random start with equal rows", Is_Known => False);
      end loop;
   end Test_Random_Problems;

begin
   Test_One_Input;
   Test_Soft_Limit;
   Test_Two_Inputs;
   Test_Equal_Rows;
   Test_Contradictions;
   Test_Not_Convex;
   Test_Invalid_Data;
   Test_Limits_Of_Solver;
   Test_Extreme_Values;
   Test_Too_Large_Values;
   Test_Cancellation;
   Test_Large_Limit;
   Test_Empty_Problem;
   Test_Random_Problems (Inputs => 2, Forms => 1, Slacks => 1, Rows => 3);
   Test_Random_Problems (Inputs => 5, Forms => 4, Slacks => 3, Rows => 12);
   Test_Random_Problems (Inputs => 20, Forms => 15, Slacks => 10, Rows => 80);
   Test_Random_Problems (Inputs => 40, Forms => 60, Slacks => 40, Rows => 300);
   Report;
end Test_Solver;

with Ada.Command_Line;
with Ada.Containers.Generic_Array_Sort;
with Ada.Containers.Indefinite_Vectors;
with Ada.Numerics.Float_Random;              use Ada.Numerics.Float_Random;
with Ada.Numerics.Long_Elementary_Functions; use Ada.Numerics.Long_Elementary_Functions;
with Ada.Text_IO;                            use Ada.Text_IO;
with Checks;                                 use Checks;
with Merit.Checker;                          use Merit.Checker;
with Merit.Enclosures;                       use Merit.Enclosures;
with Merit.Problems;                         use Merit.Problems;
with Merit.Solver;                           use Merit.Solver;
with Recordings;                             use Recordings;
with Solving;                                use Solving;

--  Solves recorded problems of a vehicle controller, and changed variants of them. The checker examines each solution.
--  The argument is the path of the file.

procedure Test_Recorded_Solver is

   package Recording_Vectors is new Ada.Containers.Indefinite_Vectors (Positive, Recording);
   package Solution_Vectors is new Ada.Containers.Indefinite_Vectors (Positive, Solution);

   Items     : Recording_Vectors.Vector;
   Solutions : Solution_Vectors.Vector;  --  Of the solver, from a cold start

   --  At most the smallest eigenvalue of each Hessian: it is 0.036 for the problem warthog_cap_012.
   Smallest_Eigenvalue : constant := 0.03;

   --  Statistics of a group of solves

   type Count_Vector is array (Positive range <>) of Natural;
   procedure Sort is new Ada.Containers.Generic_Array_Sort (Positive, Natural, Count_Vector);

   type Statistics is record
      Count            : Natural := 0;
      Iterations       : Count_Vector (1 .. 200) := [others => 0];
      Largest_Move     : Long_Float := 0.0;
      Largest_Residual : Long_Float := 0.0;
   end record;

   procedure Include (Item : in out Statistics; Result : Outcome_Report) is
   begin
      Item.Count := @ + 1;
      Item.Iterations (Item.Count) := Result.Iterations;
      if Result.Finding.Status = Measured then
         Item.Largest_Move := Long_Float'Max (@, Result.Finding.Largest_Move);
         Item.Largest_Residual := Long_Float'Max (@, Sqrt (Result.Finding.Residual_Squared));
      end if;
   end Include;

   procedure Print (Item : in out Statistics; Name : String) is
   begin
      Sort (Item.Iterations (1 .. Item.Count));
      Put_Line
        (Name
         & ":"
         & Item.Count'Image
         & " problems, iterations median"
         & Item.Iterations (Item.Count / 2 + 1)'Image
         & ", 90%"
         & Item.Iterations (Item.Count * 9 / 10 + 1)'Image
         & ", most"
         & Item.Iterations (Item.Count)'Image
         & ", largest move"
         & Item.Largest_Move'Image
         & ", largest residual"
         & Item.Largest_Residual'Image);
   end Print;

   --  Solves each problem. Given is a changed copy of the problem of the recording, and Answer is its start.
   procedure For_Each_Problem
     (Name             : String;
      Change           : not null access function (Item : Recording) return Problem;
      Start            : not null access function (Given : Problem; Index : Positive) return Solution;
      Expected         : Merit.Solver.Outcome := Solved;
      Iterations       : Natural := 1000;
      Claim            : Factor := Smallest_Eigenvalue;
      Distance         : Factor := 1.0E-6)
   is
      Totals : Statistics;
   begin
      for Index in 1 .. Items.Last_Index loop
         declare
            Given  : constant Problem := Change (Items (Index));
            Answer : Solution := Start (Given, Index);
            Result : Outcome_Report;
         begin
            Solve (Given, Answer, Result, (Iterations, 1.0E-7), Claim, (1.0E-5, Distance));
            Include (Totals, Result);
            Check
              (Result.Status = Expected or else (Expected = Iteration_Limit and then Result.Status = Solved),
               Name & Index'Image & ": the status is " & Result.Status'Image);
            if Result.Status = Solved then
               Check (Result.Accepted, Name & Index'Image & ": the checker accepts the solution");
            end if;
            Check
              (Result.Finding.Status = Measured
               and then Sqrt (Result.Finding.Residual_Squared) <= Claim * Distance,
               Name & Index'Image & ": the residual is small");
         end;
      end loop;
      Print (Totals, Name);
   end For_Each_Problem;

   --  Starts

   function Zeros (Given : Problem; Index : Positive) return Solution
   is (Cold_Start (Given))
   with Pre => Index > 0;

   function Own_Solution (Given : Problem; Index : Positive) return Solution
   is (Solutions (Index))
   with Pre => Same_Sizes (Given, Solutions (Index));

   function Solution_Of_DAQP (Given : Problem; Index : Positive) return Solution
   is (Items (Index).Answer)
   with Pre => Same_Sizes (Given, Items (Index).Answer);

   --  The solution of another problem with the same sizes
   function Other_Solution (Given : Problem; Index : Positive) return Solution is
      Other : Positive := Index;
   begin
      loop
         Other := (Other + 6) mod Items.Last_Index + 1;
         exit when Same_Sizes (Given, Solutions (Other));
      end loop;
      Check (Other /= Index, "another problem has the same sizes");
      return Solutions (Other);
   end Other_Solution;

   Source : Generator;

   function Random_Multipliers (Given : Problem; Index : Positive) return Solution is
      Result : Solution := Cold_Start (Given);

      procedure Fill (Values : in out Vector) is
      begin
         for Value of Values loop
            if Random (Source) < 0.125 then
               Value := 2000.0 * Long_Float (Random (Source)) - 1000.0;
            end if;
         end loop;
      end Fill;
   begin
      Reset (Source, Index);
      Fill (Result.Input_Multipliers);
      Fill (Result.Slack_Multipliers);
      Fill (Result.Row_Multipliers);
      return Result;
   end Random_Multipliers;

   --  Changes

   function Same (Item : Recording) return Problem
   is (Item.Given);

   function Changed_Gradient (Item : Recording) return Problem is
      Result : Problem := Item.Given;
      Length : Long_Float := 0.0;
   begin
      Reset (Source, 1);
      for Value of Result.Gradient loop
         Length := @ + Value * Value;
      end loop;
      Length := Sqrt (Length / Long_Float (Result.Input_Count));
      for Value of Result.Gradient loop
         Value := @ + 0.04 * Length * (2.0 * Long_Float (Random (Source)) - 1.0);
      end loop;
      return Result;
   end Changed_Gradient;

   function Rows_Twice (Item : Recording) return Problem is
      Given  : Problem renames Item.Given;
      Result : Problem (Given.Input_Count, Given.Form_Count, Given.Slack_Count, 2 * Given.Row_Count);
   begin
      Result.Slack_Weight := Given.Slack_Weight;
      Result.Hessian := Given.Hessian;
      Result.Gradient := Given.Gradient;
      Result.Input_Lower := Given.Input_Lower;
      Result.Input_Upper := Given.Input_Upper;
      Result.Forms := Given.Forms;
      for Index in 1 .. Given.Row_Count loop
         Result.Rows (2 * Index - 1) := Given.Rows (Index);
         Result.Rows (2 * Index) := Given.Rows (Index);
      end loop;
      return Result;
   end Rows_Twice;

   function Half_Of_Inputs_Fixed (Item : Recording) return Problem is
      Result : Problem := Item.Given;
      Middle : Factor;
   begin
      for Input in 1 .. Result.Input_Count loop
         if Input mod 2 = 1 then
            Middle :=
              0.5 * (Factor'Max (Result.Input_Lower (Input), -5.0) + Factor'Min (Result.Input_Upper (Input), 5.0));
            Result.Input_Lower (Input) := Middle;
            Result.Input_Upper (Input) := Middle;
         end if;
      end loop;
      return Result;
   end Half_Of_Inputs_Fixed;

   --  The inputs with even numbers are the turn of the vehicle.
   function Small_Turn_Weights (Item : Recording) return Problem is
      Result : Problem := Item.Given;

      function Scale (Input : Positive) return Factor
      is (if Input mod 2 = 0 then 0.02 else 1.0);
   begin
      for Input in 1 .. Result.Input_Count loop
         Result.Gradient (Input) := @ * Scale (Input);
         for Column in 1 .. Input loop
            Result.Hessian (Input, Column) := @ * Scale (Input) * Scale (Column);
         end loop;
      end loop;
      return Result;
   end Small_Turn_Weights;

   procedure Raise_First_Weights (Given : in out Problem) is
   begin
      for Input in 1 .. 2 loop
         Given.Hessian (Input, Input) := @ * 10_000.0;
      end loop;
   end Raise_First_Weights;

   --  As at a control rate of 1 kHz
   function High_Rate (Item : Recording) return Problem is
      Result : Problem := Item.Given;
   begin
      Raise_First_Weights (Result);
      return Result;
   end High_Rate;

   function High_Rate_With_Small_Weights (Item : Recording) return Problem is
      Result : Problem := Small_Turn_Weights (Item);
   begin
      Raise_First_Weights (Result);
      return Result;
   end High_Rate_With_Small_Weights;

   --  Two equal rows without a slack get limits that contradict each other.
   function Contradicting_Rows (Item : Recording) return Problem is
      Result : Problem := Rows_Twice (Item);
   begin
      for Index in 1 .. Item.Given.Row_Count loop
         if Item.Given.Rows (Index).Slack = No_Index and then Item.Given.Rows (Index).Upper < Infinite_Limit then
            Result.Rows (2 * Index).Lower := Item.Given.Rows (Index).Upper + 0.1;
            Result.Rows (2 * Index).Upper := Infinite_Limit;
            return Result;
         end if;
      end loop;
      Check (False, "a recorded problem has a row without a slack");
      return Result;
   end Contradicting_Rows;

   procedure Store_Solutions is
   begin
      for Item of Items loop
         declare
            Answer : Solution := Cold_Start (Item.Given);
            Result : Outcome_Report;
         begin
            Solve (Item.Given, Answer, Result);
            Solutions.Append (Answer);
         end;
      end loop;
   end Store_Solutions;

   procedure Test_Start_At_Solution is
   begin
      for Index in 1 .. Items.Last_Index loop
         declare
            Answer : Solution := Solutions (Index);
            Result : Outcome_Report;
         begin
            Solve (Items (Index).Given, Answer, Result);
            Check (Result.Iterations = 1, "a start at the solution of a recorded problem needs one iteration");
         end;
      end loop;
   end Test_Start_At_Solution;

   Input_File : File;
begin
   Open (Input_File, Ada.Command_Line.Argument (1));
   for Index in 1 .. Recordings.Count (Input_File) loop
      Items.Append (Read (Input_File, Name (Input_File, Index)));
   end loop;
   Close (Input_File);
   Store_Solutions;

   For_Each_Problem ("cold", Same'Access, Zeros'Access);
   For_Each_Problem ("own solution", Same'Access, Own_Solution'Access);
   For_Each_Problem ("solution of DAQP", Same'Access, Solution_Of_DAQP'Access);
   For_Each_Problem ("changed gradient", Changed_Gradient'Access, Own_Solution'Access);
   For_Each_Problem ("solution of another problem", Same'Access, Other_Solution'Access);
   For_Each_Problem ("random multipliers", Same'Access, Random_Multipliers'Access);
   For_Each_Problem ("each row twice", Rows_Twice'Access, Zeros'Access);
   For_Each_Problem ("half of the inputs fixed", Half_Of_Inputs_Fixed'Access, Zeros'Access);
   --  The smallest eigenvalue of these problems is 1.4E-5. The distance permits the same residual as an eigenvalue of
   --  0.005 with a distance of 1.0E-6.
   For_Each_Problem
     ("small turn weights", Small_Turn_Weights'Access, Zeros'Access, Claim => 1.0E-5, Distance => 5.0E-4);
   For_Each_Problem
     ("high rate, small turn weights",
      High_Rate_With_Small_Weights'Access,
      Zeros'Access,
      Claim    => 1.0E-5,
      Distance => 5.0E-4);
   --  The intervals of the checker are wide for these Hessians: the true residual is approximately 1.0E-8.
   For_Each_Problem ("high rate", High_Rate'Access, Zeros'Access, Distance => 1.0E-5);
   For_Each_Problem ("contradicting rows", Contradicting_Rows'Access, Zeros'Access, Expected => Infeasible);
   for Cap of Count_Vector'[1, 10, 50, 100] loop
      For_Each_Problem
        ("at most" & Cap'Image & " iterations",
         Same'Access,
         Zeros'Access,
         Expected   => Iteration_Limit,
         Iterations => Cap);
   end loop;
   Test_Start_At_Solution;
   Report;
end Test_Recorded_Solver;

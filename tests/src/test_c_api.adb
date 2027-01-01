with Ada.Numerics.Float_Random; use Ada.Numerics.Float_Random;
with Interfaces.C;
with System.Storage_Elements;   use System.Storage_Elements;
with Checks;                    use Checks;
with Merit.C_Api;               use Merit.C_Api;
with Merit.Checker;             use Merit.Checker;
with Merit.Enclosures;          use Merit.Enclosures;
with Merit.Problems;            use Merit.Problems;
with Merit.Solver;
with Random_Problems;           use Random_Problems;

--  Compares the C interface with direct calls of the checker and the solver for random problems. Both must give the
--  same values, bit for bit. tests/c/ has the tests from C.

procedure Test_C_Api is

   Claim  : constant := 0.05;
   Limits : aliased constant C_Tolerances := (Move => 1.0E-9, Distance => 1.0E-9);
   Source : Generator;

   type C_Rows is array (Positive range <>) of C_Row with Convention => C;

   function To_C (Rows : Row_Vector) return C_Rows
   is ([for Index in Rows'Range =>
          (First              => Rows (Index).First,
           Second             => Rows (Index).Second,
           Slack              => Rows (Index).Slack,
           First_Coefficient  => Rows (Index).First_Coefficient,
           Second_Coefficient => Rows (Index).Second_Coefficient,
           Slack_Coefficient  => Rows (Index).Slack_Coefficient,
           Lower              => Rows (Index).Lower,
           Upper              => Rows (Index).Upper)]);

   --  The result contains the addresses of Given and Rows.
   function To_C (Given : Problem; Rows : C_Rows) return C_Problem
   is (Input_Count  => Given.Input_Count,
       Form_Count   => Given.Form_Count,
       Slack_Count  => Given.Slack_Count,
       Row_Count    => Given.Row_Count,
       Slack_Weight => Given.Slack_Weight,
       Hessian      => Given.Hessian'Address,
       Gradient     => Given.Gradient'Address,
       Input_Lower  => Given.Input_Lower'Address,
       Input_Upper  => Given.Input_Upper'Address,
       Forms        => Given.Forms'Address,
       Rows         => Rows'Address);

   function All_Multipliers (Answer : Solution) return Vector
   is (Answer.Input_Multipliers & Answer.Slack_Multipliers & Answer.Row_Multipliers);

   procedure Compare (Given : Problem; Answer : Solution; Expected : C_Status; Name : String) is
      Work     : Workspace
        (Given.Input_Count, Given.Input_Count + Given.Form_Count, Given.Input_Count + Given.Slack_Count);
      L        : Matrix (1 .. Given.Input_Count, 1 .. Given.Input_Count);
      Direct   : Measurement;
      Accepted : Boolean;

      Rows          : constant C_Rows := To_C (Given.Rows);
      Multipliers   : constant Vector := All_Multipliers (Answer);
      Given_From_C  : aliased constant C_Problem := To_C (Given, Rows);
      Answer_From_C : aliased constant C_Solution :=
        (Inputs => Answer.Inputs'Address, Slacks => Answer.Slacks'Address, Multipliers => Multipliers'Address);
      Bytes         : constant Interfaces.C.size_t :=
        Memory_Size (Given.Input_Count, Given.Form_Count, Given.Slack_Count, Given.Row_Count);
      Memory        : Storage_Array (1 .. Storage_Offset (Bytes)) with Alignment => 16;
      Finding       : aliased C_Finding;
      Status        : C_Status;
   begin
      Verify (Given, Answer, Claim, (Limits.Move, Limits.Distance), Work, L, Direct, Accepted);
      Status :=
        Verify
          (Given_From_C'Unchecked_Access,
           Answer_From_C'Unchecked_Access,
           Claim,
           Limits'Unchecked_Access,
           Memory'Address,
           Bytes,
           Finding'Unchecked_Access);
      Check (Status = Expected, "the status is " & Expected'Image & " in " & Name);
      Check (Accepted = (Status = Merit.C_Api.Accepted), "both calls decide the same in " & Name);
      Check
        (Finding = (Direct.Residual_Squared, Direct.Largest_Move, Direct.Curvature),
         "both calls measure the same values in " & Name);
   end Compare;

   --  Answer is the start, then the result of the direct call.
   procedure Compare_Solve (Given : Problem; Answer : in out Solution; Max_Iterations : Natural; Name : String) is
      Work       : Merit.Solver.Workspace
        (Input_Count      => Given.Input_Count,
         Expression_Count => Given.Input_Count + Given.Form_Count,
         Slack_Count      => Given.Slack_Count,
         Row_Count        => Given.Row_Count,
         Constraint_Count => Given.Input_Count + Given.Slack_Count + Given.Row_Count,
         Capacity         => Given.Input_Count + Given.Slack_Count + 1);
      Direct     : Merit.Solver.Outcome;
      Iterations : Natural;

      Rows              : constant C_Rows := To_C (Given.Rows);
      Given_From_C      : aliased constant C_Problem := To_C (Given, Rows);
      Inputs            : Vector (1 .. Given.Input_Count) := [others => 0.0];
      Slacks            : Vector (1 .. Given.Slack_Count) := [others => 0.0];
      Multipliers       : Vector := All_Multipliers (Answer);
      Answer_From_C     : aliased constant C_Solution := (Inputs'Address, Slacks'Address, Multipliers'Address);
      Limits_From_C     : aliased constant C_Solver_Limits := (Max_Iterations, 1.0E-7);
      Bytes             : constant Interfaces.C.size_t :=
        Solver_Memory_Size (Given.Input_Count, Given.Form_Count, Given.Slack_Count, Given.Row_Count);
      Guard             : constant := 64;
      Memory            : Storage_Array (1 .. Storage_Offset (Bytes) + Guard) := [others => 16#A5#]
      with Alignment => 16;
      Iterations_From_C : aliased Integer;
      Status            : C_Solver_Status;
   begin
      Merit.Solver.Solve (Given, (Max_Iterations, 1.0E-7), Answer, Work, Iterations, Direct);
      Status :=
        Solve
          (Given_From_C'Unchecked_Access,
           Answer_From_C'Unchecked_Access,
           Limits_From_C'Unchecked_Access,
           Memory'Address,
           Bytes,
           Iterations_From_C'Unchecked_Access);
      Check (Status'Image = Direct'Image, "both calls of the solver have the same status for " & Name);
      Check (Iterations_From_C = Iterations, "both calls of the solver need the same iterations for " & Name);
      Check
        (Inputs = Answer.Inputs and then Slacks = Answer.Slacks and then Multipliers = All_Multipliers (Answer),
         "both calls of the solver give the same answer for " & Name);
      Check
        ((for all Item of Memory (Memory'Last - Guard + 1 .. Memory'Last) => Item = 16#A5#),
         "the solver writes only the memory that it asks for, for " & Name);
   end Compare_Solve;

   --  A cold start, a start that the iteration limit stopped, and a warm start
   procedure Compare_Solves (Given : Problem; Name : String) is
      Answer : Solution (Given.Input_Count, Given.Slack_Count, Given.Row_Count) :=
        (Given.Input_Count, Given.Slack_Count, Given.Row_Count, others => [others => 0.0]);
   begin
      Compare_Solve (Given, Answer, 2, "two iterations of " & Name);
      Compare_Solve (Given, Answer, 1000, "the rest of " & Name);
      Compare_Solve (Given, Answer, 1000, "a warm start of " & Name);
      Compare (Given, Answer, Accepted, "the answer of the solver for " & Name);
   end Compare_Solves;

   procedure Test_Random_Problem (Inputs, Forms, Slacks, Rows : Size; Name : String) is
      Given  : Problem (Inputs, Forms, Slacks, Rows);
      Answer : Solution (Inputs, Slacks, Rows);
   begin
      Generate (Source, Given, Answer);
      Compare (Given, Answer, Accepted, "the optimum of " & Name);
      Compare_Solves (Given, Name);
      for Input of Answer.Inputs loop
         Input := @ + Long_Float (Random (Source));
      end loop;
      for Slack of Answer.Slacks loop
         Slack := @ + Long_Float (Random (Source));
      end loop;
      Compare (Given, Answer, Out_Of_Tolerance, "a wrong solution of " & Name);
   end Test_Random_Problem;

begin
   Reset (Source, Initiator => 1);
   for Round in 1 .. 100 loop
      Test_Random_Problem (6, 4, 3, 15, "a small problem" & Round'Image);
      Test_Random_Problem (5, 0, 1, 8, "a problem without forms" & Round'Image);
   end loop;
   Test_Random_Problem (60, 91, 60, 700, "a large problem");
   Report;
end Test_C_Api;

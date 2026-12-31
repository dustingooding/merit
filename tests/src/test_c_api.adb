with Ada.Numerics.Float_Random; use Ada.Numerics.Float_Random;
with Interfaces.C;
with System.Storage_Elements;   use System.Storage_Elements;
with Checks;                    use Checks;
with Merit.C_Api;               use Merit.C_Api;
with Merit.Checker;             use Merit.Checker;
with Merit.Enclosures;          use Merit.Enclosures;
with Merit.Problems;            use Merit.Problems;
with Random_Problems;           use Random_Problems;

--  Compares the C interface with a direct call of the checker for random problems. Both must measure the same values,
--  bit for bit. tests/c/ has the tests from C.

procedure Test_C_Api is

   Claim  : constant := 0.05;
   Limits : aliased constant C_Tolerances := (Move => 1.0E-9, Distance => 1.0E-9);
   Source : Generator;

   procedure Compare (Given : Problem; Answer : Solution; Expected : C_Status; Name : String) is
      Work     : Workspace
        (Given.Input_Count, Given.Input_Count + Given.Form_Count, Given.Input_Count + Given.Slack_Count);
      L        : Matrix (1 .. Given.Input_Count, 1 .. Given.Input_Count);
      Direct   : Measurement;
      Accepted : Boolean;

      Rows          : array (1 .. Given.Row_Count) of C_Row with Convention => C;
      Multipliers   : constant Vector := Answer.Input_Multipliers & Answer.Slack_Multipliers & Answer.Row_Multipliers;
      Given_From_C  : aliased constant C_Problem :=
        (Input_Count  => Given.Input_Count,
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
      Answer_From_C : aliased constant C_Solution :=
        (Inputs => Answer.Inputs'Address, Slacks => Answer.Slacks'Address, Multipliers => Multipliers'Address);
      Bytes         : constant Interfaces.C.size_t :=
        Memory_Size (Given.Input_Count, Given.Form_Count, Given.Slack_Count, Given.Row_Count);
      Memory        : Storage_Array (1 .. Storage_Offset (Bytes)) with Alignment => 16;
      Finding       : aliased C_Finding;
      Status        : C_Status;
   begin
      for Index in Rows'Range loop
         Rows (Index) :=
           (First              => Given.Rows (Index).First,
            Second             => Given.Rows (Index).Second,
            Slack              => Given.Rows (Index).Slack,
            First_Coefficient  => Given.Rows (Index).First_Coefficient,
            Second_Coefficient => Given.Rows (Index).Second_Coefficient,
            Slack_Coefficient  => Given.Rows (Index).Slack_Coefficient,
            Lower              => Given.Rows (Index).Lower,
            Upper              => Given.Rows (Index).Upper);
      end loop;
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

   procedure Test_Random_Problem (Inputs, Forms, Slacks, Rows : Size; Name : String) is
      Given  : Problem (Inputs, Forms, Slacks, Rows);
      Answer : Solution (Inputs, Slacks, Rows);
   begin
      Generate (Source, Given, Answer);
      Compare (Given, Answer, Accepted, "the optimum of " & Name);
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

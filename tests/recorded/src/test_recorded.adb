with Ada.Command_Line;
with Ada.Numerics.Long_Elementary_Functions; use Ada.Numerics.Long_Elementary_Functions;
with Ada.Text_IO;                            use Ada.Text_IO;
with Checks;                                 use Checks;
with Merit.Checker;                          use Merit.Checker;
with Merit.Enclosures;                       use Merit.Enclosures;
with Merit.Problems;                         use Merit.Problems;
with Recordings;                             use Recordings;

--  Checks the solutions of the solver DAQP for recorded problems of a vehicle controller. The argument is the path of
--  the file.

procedure Test_Recorded is

   --  The content of the file. docs/development.md states the same numbers.
   Expected_Problems         : constant := 96;
   Expected_Iteration_Limits : constant := 45;

   --  Half of the smallest weight on the diagonal of the Hessian
   Claim : constant := 0.05;

   --  DAQP uses 1.0E-6 for the largest violation of a limit.
   Limits : constant Tolerances := (Move => 1.0E-5, Distance => 1.0E-6);

   function Measure (Given : Problem; Answer : Solution) return Measurement is
      Work   : Workspace
        (Given.Input_Count, Given.Input_Count + Given.Form_Count, Given.Input_Count + Given.Slack_Count);
      L      : Matrix (1 .. Given.Input_Count, 1 .. Given.Input_Count);
      Result : Measurement;
   begin
      Check (Given, Answer, Claim, Work, L, Result);
      return Result;
   end Measure;

   procedure Print (Name : String; Status : Solver_Status; Result : Measurement) is
   begin
      Put (Name & ": " & Status'Image & ", " & Result.Status'Image);
      if Result.Status = Measured then
         Put
           (", move"
            & Result.Largest_Move'Image
            & ", residual"
            & Sqrt (Result.Residual_Squared)'Image
            & ", curvature"
            & Result.Curvature'Image);
      end if;
      New_Line;
   end Print;

   procedure Test_Changed_Solutions (Item : Recording; Name : String) is
      Wrong : Solution := Item.Answer;
   begin
      Wrong.Inputs (1) := @ + 1.0E-3;
      Check (not Is_Accepted (Measure (Item.Given, Wrong), Limits), "a changed input is rejected in " & Name);
      Wrong := Item.Answer;
      for Multiplier of Wrong.Row_Multipliers loop
         if abs Multiplier > 1.0E-3 then
            Multiplier := -@;
            Check
              (not Is_Accepted (Measure (Item.Given, Wrong), Limits),
               "a multiplier with the wrong sign is rejected in " & Name);
            exit;
         end if;
      end loop;
   end Test_Changed_Solutions;

   procedure Test (Item : Recording; Name : String) is
      Result : constant Measurement := Measure (Item.Given, Item.Answer);
   begin
      Print (Name, Item.Status, Result);
      if Item.Status = Iteration_Limit then
         Check (not Is_Accepted (Result, Limits), "the point at the iteration limit is rejected in " & Name);
      else
         Check (Is_Accepted (Result, Limits), "the solution is accepted in " & Name);
         Test_Changed_Solutions (Item, Name);
      end if;
   end Test;

   Source           : File;
   Iteration_Limits : Natural := 0;
begin
   Open (Source, Ada.Command_Line.Argument (1));
   Check (Recordings.Count (Source) = Expected_Problems, "the file contains all recorded problems");
   for Index in 1 .. Recordings.Count (Source) loop
      declare
         Item : constant Recording := Read (Source, Name (Source, Index));
      begin
         Test (Item, Name (Source, Index));
         if Item.Status = Iteration_Limit then
            Iteration_Limits := @ + 1;
         end if;
      end;
   end loop;
   Check (Iteration_Limits = Expected_Iteration_Limits, "DAQP stopped at the iteration limit for the expected number");
   Close (Source);
   Report;
end Test_Recorded;

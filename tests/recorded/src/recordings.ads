with Merit.Problems; use Merit.Problems;
private with Interfaces;

--  Reads the recorded problems from an HDF5 file. docs/problem.md defines the layout of the file.

package Recordings is

   type Solver_Status is (Solved, Solved_Inaccurate, Iteration_Limit);

   type Recording (Input_Count, Form_Count, Slack_Count, Row_Count : Size) is record
      Status : Solver_Status;
      Given  : Problem (Input_Count, Form_Count, Slack_Count, Row_Count);
      Answer : Solution (Input_Count, Slack_Count, Row_Count);
   end record;

   type File is limited private;

   --  Raised if the file does not have the expected layout.
   Format_Error : exception;

   procedure Open (Item : out File; Path : String);
   procedure Close (Item : in out File);

   function Count (Item : File) return Natural;
   function Name (Item : File; Index : Positive) return String
   with Pre => Index <= Count (Item);
   function Read (Item : File; Name : String) return Recording;

private

   use type Interfaces.Integer_64;

   type File is record
      Id : Interfaces.Integer_64 := -1;
   end record;

end Recordings;

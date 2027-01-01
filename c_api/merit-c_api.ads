with Interfaces.C;
with System;
with Merit.Checker;
with Merit.Enclosures;
with Merit.Problems;

--  The C interface of the checker. merit/merit.h describes the functions and the types.
--
--  This package is not in SPARK, because it uses the addresses that a C program gives. It examines the preconditions of
--  Merit.Checker.Verify that the types of C cannot state, copies the data, and calls Verify.

package Merit.C_Api with SPARK_Mode => Off is

   type C_Row is record
      First              : Integer;
      Second             : Integer;
      Slack              : Integer;
      First_Coefficient  : Enclosures.Factor;
      Second_Coefficient : Enclosures.Factor;
      Slack_Coefficient  : Enclosures.Factor;
      Lower              : Enclosures.Factor;
      Upper              : Enclosures.Factor;
   end record
   with Convention => C;

   type C_Problem is record
      Input_Count  : Integer;
      Form_Count   : Integer;
      Slack_Count  : Integer;
      Row_Count    : Integer;
      Slack_Weight : Enclosures.Factor;
      Hessian      : System.Address;
      Gradient     : System.Address;
      Input_Lower  : System.Address;
      Input_Upper  : System.Address;
      Forms        : System.Address;
      Rows         : System.Address;
   end record
   with Convention => C;

   type C_Solution is record
      Inputs      : System.Address;
      Slacks      : System.Address;
      Multipliers : System.Address;
   end record
   with Convention => C;

   type C_Tolerances is record
      Move     : Enclosures.Factor;
      Distance : Enclosures.Factor;
   end record
   with Convention => C;

   type C_Finding is record
      Residual_Squared : Enclosures.Bound;
      Largest_Move     : Enclosures.Bound;
      Curvature        : Enclosures.Bound;
   end record
   with Convention => C;

   type C_Status is (Invalid_Call, Accepted, Out_Of_Tolerance, Invalid_Data, Missing_Limit, Too_Large)
   with Convention => C;

   type Problem_Pointer is access constant C_Problem with Convention => C;
   type Solution_Pointer is access constant C_Solution with Convention => C;
   type Tolerances_Pointer is access constant C_Tolerances with Convention => C;
   type Finding_Pointer is access all C_Finding with Convention => C;

   function Memory_Size (Input_Count, Form_Count, Slack_Count, Row_Count : Integer) return Interfaces.C.size_t
   with Export, Convention => C, External_Name => "merit_memory_size";

   function Verify
     (Given           : Problem_Pointer;
      Answer          : Solution_Pointer;
      Curvature_Claim : Enclosures.Factor;
      Limits          : Tolerances_Pointer;
      Memory          : System.Address;
      Memory_Size     : Interfaces.C.size_t;
      Finding         : Finding_Pointer) return C_Status
   with Export, Convention => C, External_Name => "merit_verify";

private

   use Merit.Checker;
   use Merit.Enclosures;
   use Merit.Problems;

   --  The content of the memory of the caller
   type Check_Memory
     (Input_Count, Form_Count, Slack_Count, Row_Count : Size;
      Expression_Count, Variable_Count                : Expression_Size)
   is record
      Given  : Problem (Input_Count, Form_Count, Slack_Count, Row_Count);
      Answer : Solution (Input_Count, Slack_Count, Row_Count);
      Work   : Workspace (Input_Count, Expression_Count, Variable_Count);
      L      : Matrix (1 .. Input_Count, 1 .. Input_Count);
   end record;

end Merit.C_Api;

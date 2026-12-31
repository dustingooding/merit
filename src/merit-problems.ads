with Merit.Enclosures; use Merit.Enclosures;

--  The quadratic program and its solution. docs/problem.md defines them.

package Merit.Problems with SPARK_Mode is

   Largest_Size : constant := 2 ** 16;
   subtype Size is Integer range 0 .. Largest_Size;

   --  An upper limit of this value or more, and a lower limit of the negative value or less, is no limit.
   Infinite_Limit : constant := 1.0E30;

   --  Lower <= First_Coefficient * e (First) + Second_Coefficient * e (Second) + Slack_Coefficient * s (Slack)
   --  <= Upper.
   --  The expressions e are the inputs, then the forms. All indexes start at 0, also in Ada, as in docs/problem.md.
   type Row is record
      First              : Integer;
      Second             : Integer;
      Slack              : Integer;
      First_Coefficient  : Factor;
      Second_Coefficient : Factor;
      Slack_Coefficient  : Factor;
      Lower              : Factor;
      Upper              : Factor;
   end record;

   No_Index : constant := -1;

   type Row_Vector is array (Positive range <>) of Row;

   type Problem (Input_Count, Form_Count, Slack_Count, Row_Count : Size) is record
      Slack_Weight : Factor;
      Hessian      : Matrix (1 .. Input_Count, 1 .. Input_Count);
      Gradient     : Vector (1 .. Input_Count);
      Input_Lower  : Vector (1 .. Input_Count);
      Input_Upper  : Vector (1 .. Input_Count);
      Forms        : Matrix (1 .. Form_Count, 1 .. Input_Count);
      Rows         : Row_Vector (1 .. Row_Count);
   end record;

   type Solution (Input_Count, Slack_Count, Row_Count : Size) is record
      Inputs            : Vector (1 .. Input_Count);
      Slacks            : Vector (1 .. Slack_Count);
      Input_Multipliers : Vector (1 .. Input_Count);
      Slack_Multipliers : Vector (1 .. Slack_Count);
      Row_Multipliers   : Vector (1 .. Row_Count);
   end record;

   function Same_Sizes (Given : Problem; Answer : Solution) return Boolean
   is (Given.Input_Count = Answer.Input_Count
       and then Given.Slack_Count = Answer.Slack_Count
       and then Given.Row_Count = Answer.Row_Count)
   with Potentially_Invalid => (Given, Answer);

   function Has_Valid_Indexes (Item : Row; Expression_Count, Slack_Count : Natural) return Boolean
   is (Item.First in 0 .. Expression_Count - 1
       and then Item.Second in No_Index .. Expression_Count - 1
       and then Item.Slack in No_Index .. Slack_Count - 1);

   function Has_Valid_Indexes (Given : Problem) return Boolean
   is (for all Item of Given.Rows =>
         Has_Valid_Indexes (Item, Given.Input_Count + Given.Form_Count, Given.Slack_Count));

   --  True if each number is in the range of its type. An IEEE infinity or a NaN is not.

   function Has_Valid_Numbers (Given : Problem) return Boolean
   with Global => null, Potentially_Invalid => Given, Post => Has_Valid_Numbers'Result = Given'Valid_Scalars;

   function Has_Valid_Numbers (Answer : Solution) return Boolean
   with Global => null, Potentially_Invalid => Answer, Post => Has_Valid_Numbers'Result = Answer'Valid_Scalars;

end Merit.Problems;

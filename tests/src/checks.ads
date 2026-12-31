--  Counts and reports the failed checks of a test program.

package Checks is

   procedure Check (Condition : Boolean; Behavior : String);

   --  Sets the exit status of the program. Call it last.
   procedure Report;

end Checks;

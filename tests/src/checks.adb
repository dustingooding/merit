with Ada.Command_Line;
with Ada.Text_IO; use Ada.Text_IO;

package body Checks is

   Total    : Natural := 0;
   Failures : Natural := 0;

   procedure Check (Condition : Boolean; Behavior : String) is
   begin
      Total := Total + 1;
      if not Condition then
         Failures := Failures + 1;
         Put_Line ("FAILED: " & Behavior);
      end if;
   end Check;

   procedure Report is
   begin
      Put_Line (Total'Image & " checks," & Failures'Image & " failures");
      if Total = 0 or else Failures > 0 then
         Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
      end if;
   end Report;

end Checks;

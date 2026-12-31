with Ada.Numerics.Float_Random; use Ada.Numerics.Float_Random;
with Merit.Problems;            use Merit.Problems;

--  Random problems with a known optimum. The generator selects the point, the active limits and the multipliers first.
--  Then it calculates the gradient and the limits that make this point the optimum.

package Random_Problems is

   --  No eigenvalue of the Hessian of the inputs is below this value.
   Smallest_Eigenvalue : constant := 0.1;

   --  The first Slack_Count rows are soft limits, one for each slack. The first of them is violated, so its slack is
   --  more than zero. The first of the other rows is active. The first input is at its upper limit.
   procedure Generate (Source : Generator; Given : out Problem; Answer : out Solution)
   with
     Pre =>
       Given.Input_Count > 1
       and then Given.Slack_Count > 0
       and then Given.Row_Count > Given.Slack_Count
       and then Same_Sizes (Given, Answer);

end Random_Problems;

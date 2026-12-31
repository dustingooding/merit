with Merit.Enclosures; use Merit.Enclosures;
with Merit.Exact;
with Merit.Problems;   use Merit.Problems;
with Merit.Residuals;  use Merit.Residuals;

--  Measures the largest move of a limit.

package Merit.Moves with SPARK_Mode is

   --  Values are the expressions of the solution. Limits_Exist is False if a multiplier belongs to a limit that does
   --  not exist. Then Move has no meaning.
   procedure Measure_Moves
     (Given        : Problem;
      Answer       : Solution;
      Values       : Small_Enclosure_Vector;
      Move         : out Bound;
      Limits_Exist : out Boolean)
   with
     Global => null,
     Pre    =>
       Exact.Is_Consistent (Given, Answer)
       and then Values'First = 1
       and then Values'Last = Given.Input_Count + Given.Form_Count
       and then Contain_Expressions (Given, Answer, Values),
     Post   => (if Limits_Exist then Exact.All_Moves_Within (Given, Answer, Real (Move)));

end Merit.Moves;

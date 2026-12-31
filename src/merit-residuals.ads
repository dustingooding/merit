with SPARK.Big_Reals;  use SPARK.Big_Reals;
with Merit.Enclosures; use Merit.Enclosures;
with Merit.Exact;
with Merit.Problems;   use Merit.Problems;

--  Encloses the expressions and the residual of a solution.
--
--  Fits is False if a value is too large for the next calculation. Then the results have no meaning.

package Merit.Residuals with SPARK_Mode is

   function Contain_Expressions
     (Given : Problem; Answer : Solution; Values : Small_Enclosure_Vector) return Boolean
   is (for all Index in Values'Range => Contains (Values (Index), Exact.Expression (Given, Answer, Index - 1)))
   with
     Ghost,
     Pre =>
       Same_Sizes (Given, Answer)
       and then Values'First = 1
       and then Values'Last <= Given.Input_Count + Given.Form_Count;

   procedure Evaluate_Expressions
     (Given : Problem; Answer : Solution; Values : out Small_Enclosure_Vector; Fits : out Boolean)
   with
     Global => null,
     Pre    =>
       Same_Sizes (Given, Answer)
       and then Values'First = 1
       and then Values'Last = Given.Input_Count + Given.Form_Count,
     Post   => (if Fits then Contain_Expressions (Given, Answer, Values));

   --  Forces, Residuals and Magnitudes are only memory for the calculation.
   procedure Measure_Residual
     (Given      : Problem;
      Answer     : Solution;
      Forces     : out Enclosure_Vector;
      Residuals  : out Enclosure_Vector;
      Magnitudes : out Vector;
      Squared    : out Bound;
      Fits       : out Boolean)
   with
     Global => null,
     Pre    =>
       Exact.Is_Consistent (Given, Answer)
       and then Forces'First = 1
       and then Forces'Last = Given.Input_Count + Given.Form_Count
       and then Residuals'First = 1
       and then Residuals'Last = Given.Input_Count + Given.Slack_Count
       and then Magnitudes'First = 1
       and then Magnitudes'Last = Given.Input_Count + Given.Slack_Count,
     Post   =>
       (if Fits
        then Exact.Residual_Squared (Given, Answer, Given.Input_Count + Given.Slack_Count) <= Real (Squared));

end Merit.Residuals;

with Merit.Enclosures; use Merit.Enclosures;
with Merit.Exact;
with Merit.Problems;   use Merit.Problems;

--  Measures a lower bound of the smallest eigenvalue of the Hessian.

package Merit.Curvature with SPARK_Mode is

   --  Curvature is slightly below Claim if the claim is true. If the claim is false, Curvature is far below it, and can
   --  be negative.
   --
   --  L becomes the Cholesky factor of H - Claim * I. Its accuracy is not proven, and is not necessary: Curvature
   --  contains the effect of each error in L. Row_Norms and Inverse_Pivots are only memory for the calculation. Fits is
   --  False if a value is too large for the calculation. Then Curvature has no meaning.
   procedure Measure_Curvature
     (Given          : Problem;
      Claim          : Factor;
      L              : out Matrix;
      Row_Norms      : out Enclosure_Vector;
      Inverse_Pivots : out Vector;
      Curvature      : out Bound;
      Fits           : out Boolean)
   with
     Global => null,
     Pre    =>
       L'First (1) = 1
       and then L'First (2) = 1
       and then L'Last (1) = Given.Input_Count
       and then L'Last (2) = Given.Input_Count
       and then Row_Norms'First = 1
       and then Row_Norms'Last = Given.Input_Count
       and then Inverse_Pivots'First = 1
       and then Inverse_Pivots'Last = Given.Input_Count,
     Post   => (if Fits then Exact.Shows_Curvature (Given, L, Claim, Real (Curvature)));

end Merit.Curvature;

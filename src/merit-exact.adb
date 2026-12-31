package body Merit.Exact with SPARK_Mode is

   function Shows_Curvature (Given : Problem; L : Matrix; Shift : Factor; Curvature : Big_Real) return Boolean
   is (Curvature <= Real (Given.Slack_Weight)
       and then Curvature <= Real (Shift)
       and then (for all Row in 1 .. Given.Input_Count =>
                   (for all Column in 1 .. Row =>
                      To_Real (Given.Input_Count) * abs Deviation (Given.Hessian, L, Shift, Row, Column)
                      <= Real (Shift) - Curvature)));

end Merit.Exact;

with SPARK.Big_Reals;   use SPARK.Big_Reals;
with Merit.Enclosures;  use Merit.Enclosures;
with Merit.Exact;
with Merit.Problems;    use Merit.Problems;
with Theory.Algebra;    use Theory.Algebra;
with Theory.Connection; use Theory.Connection;
with Theory.Dense;      use Theory.Dense;
with Theory.Theorems;   use Theory.Theorems;

--  The condition of Merit.Exact on the curvature gives the condition of theorems 1 and 2.

package Theory.Curvature_Connection with SPARK_Mode, Ghost is

   procedure Lemma_Hessian_Is_Symmetric (Given : Problem)
   with Global => null, Post => Is_Symmetric (Hessian (Given));

   --  Curvature |V|² <= V' H V for each vector V of the inputs and the slacks.
   procedure Lemma_Curvature
     (Given : Problem; L : Matrix; Shift : Factor; Curvature : Valid_Big_Real; V : Real_Vector)
   with
     Global => null,
     Pre    =>
       L'First (1) = 1
       and then L'First (2) = 1
       and then L'Last (1) = Given.Input_Count
       and then L'Last (2) = Given.Input_Count
       and then Merit.Exact.Shows_Curvature (Given, L, Shift, Curvature)
       and then Has_Size (V, Variable_Count (Given)),
     Post   => Curvature * Dot (V, V) <= Curvature_Along (Hessian (Given), V);

end Theory.Curvature_Connection;

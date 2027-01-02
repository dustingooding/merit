with SPARK.Big_Reals; use SPARK.Big_Reals;
with Theory.Dense;    use Theory.Dense;
with Theory.Theorems; use Theory.Theorems;

--  Theorem 3 of docs/theory.md, and the curvature of a Hessian that has a block of inputs and a diagonal of slacks.

package Theory.Curvature_Bound with SPARK_Mode, Ghost is

   --  One row of M as a vector.
   function Row_Of (M : Real_Matrix; Row : Positive) return Real_Vector
   is ([for Column in 1 .. M'Last (2) => M (Row, Column)])
   with
     Pre  => Is_Based (M) and then Row <= M'Last (1),
     Post =>
       Has_Size (Row_Of'Result, M'Last (2))
       and then (for all Column in 1 .. M'Last (2) => Row_Of'Result (Column) = M (Row, Column));

   --  An entry of L L'.
   function Square_Entry (L : Real_Matrix; Row, Column : Positive) return Valid_Big_Real
   is (Row_Dot (L, Column, Row_Of (L, Row), L'Last (2)))
   with Pre => Is_Based (L) and then Row <= L'Last (1) and then Column <= L'Last (1);

   --  An entry of E = H - Shift * I - L L'.
   function Deviation (H, L : Real_Matrix; Shift : Valid_Big_Real; Row, Column : Positive) return Valid_Big_Real
   is (H (Row, Column) - (if Row = Column then Shift else To_Real (0)) - Square_Entry (L, Row, Column))
   with
     Pre =>
       Is_Based (L)
       and then Has_Size (H, L'Last (1), L'Last (1))
       and then Row <= L'Last (1)
       and then Column <= L'Last (1);

   --  True if |E_ij| <= Bound for each entry. This is not an expression function, because the provers would expand it
   --  in each contract that only passes it on.
   function Deviates_Within (H, L : Real_Matrix; Shift, Bound : Valid_Big_Real) return Boolean
   with
     Global => null,
     Pre    => Is_Based (L) and then Has_Size (H, L'Last (1), L'Last (1)),
     Post   =>
       Deviates_Within'Result
       = (for all Row in 1 .. L'Last (1) =>
            (for all Column in 1 .. L'Last (1) => abs Deviation (H, L, Shift, Row, Column) <= Bound));

   --  (Shift - n * Bound) |V|² <= V' H V for each vector V. L can be any square matrix.
   procedure Theorem_3 (H, L : Real_Matrix; Shift, Bound : Valid_Big_Real; V : Real_Vector)
   with
     Global => null,
     Pre    =>
       Is_Based (L)
       and then L'Last (1) = L'Last (2)
       and then Has_Size (H, L'Last (1), L'Last (1))
       and then Has_Size (V, L'Last (1))
       and then Deviates_Within (H, L, Shift, Bound),
     Post   => (Shift - To_Real (V'Last) * Bound) * Dot (V, V) <= Curvature_Along (H, V);

   --  True if H has Block in its first rows and columns, Weight on the rest of its diagonal, and zeros elsewhere.
   function Has_Block (H, Block : Real_Matrix; Weight : Valid_Big_Real) return Boolean
   with
     Global => null,
     Pre    =>
       Is_Based (H)
       and then H'Last (1) = H'Last (2)
       and then Is_Based (Block)
       and then Block'Last (1) = Block'Last (2)
       and then Block'Last (1) <= H'Last (1),
     Post   =>
       Has_Block'Result
       = (for all Row in 1 .. H'Last (1) =>
            (for all Column in 1 .. H'Last (1) =>
               H (Row, Column)
               = (if Row <= Block'Last (1) and then Column <= Block'Last (1)
                  then Block (Row, Column)
                  elsif Row = Column
                  then Weight
                  else To_Real (0))));

   --  A curvature of the block that is at most Weight is also a curvature of H.
   procedure Lemma_Block_Curvature (H, Block : Real_Matrix; Weight, Curvature : Valid_Big_Real; V : Real_Vector)
   with
     Global => null,
     Pre    =>
       Is_Based (V)
       and then Has_Size (H, V'Last, V'Last)
       and then Is_Based (Block)
       and then Block'Last (1) = Block'Last (2)
       and then Block'Last (1) <= V'Last
       and then Has_Block (H, Block, Weight)
       and then Curvature <= Weight
       and then Curvature * Dot (V (1 .. Block'Last (1)), V (1 .. Block'Last (1)))
                <= Curvature_Along (Block, V (1 .. Block'Last (1))),
     Post   => Curvature * Dot (V, V) <= Curvature_Along (H, V);

end Theory.Curvature_Bound;

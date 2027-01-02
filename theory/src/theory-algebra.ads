with SPARK.Big_Reals; use SPARK.Big_Reals;
with Theory.Dense;    use Theory.Dense;

--  Rules for sums that the proofs of the theorems use.

package Theory.Algebra with SPARK_Mode, Ghost is

   --  This is not an expression function, because the provers would expand it in each contract that only passes it on.
   function Is_Symmetric (M : Real_Matrix) return Boolean
   with
     Global => null,
     Pre    => Is_Based (M) and then M'Last (1) = M'Last (2),
     Post   =>
       Is_Symmetric'Result
       = (for all Row in 1 .. M'Last (1) => (for all Column in 1 .. M'Last (1) => M (Row, Column) = M (Column, Row)));

   --  X' Y = Y' X
   procedure Lemma_Dot_Order (X, Y : Real_Vector)
   with Global => null, Pre => Is_Based (X) and then Has_Size (Y, X'Last), Post => Dot (X, Y) = Dot (Y, X);

   --  V' (X + Factor * Y) = V' X + Factor * V' Y
   procedure Lemma_Dot_Combination (V, Z, X, Y : Real_Vector; Factor : Valid_Big_Real)
   with
     Global => null,
     Pre    =>
       Is_Based (V)
       and then Has_Size (X, V'Last)
       and then Has_Size (Y, V'Last)
       and then Has_Size (Z, V'Last)
       and then Is_Combination (Z, X, Y, Factor),
     Post   => Dot (V, Z) = Dot (V, X) + Factor * Dot (V, Y);

   --  M (X + Factor * Y) = M X + Factor * M Y
   procedure Lemma_Product_Combination (M : Real_Matrix; Z, X, Y : Real_Vector; Factor : Valid_Big_Real)
   with
     Global => null,
     Pre    =>
       Is_Based (M)
       and then Has_Size (X, M'Last (2))
       and then Has_Size (Y, M'Last (2))
       and then Has_Size (Z, M'Last (2))
       and then Is_Combination (Z, X, Y, Factor),
     Post   => Is_Combination (Product (M, Z), Product (M, X), Product (M, Y), Factor);

   --  X' (M Y) = (M' X)' Y
   procedure Lemma_Exchange (M : Real_Matrix; X, Y : Real_Vector)
   with
     Global => null,
     Pre    => Is_Based (M) and then Has_Size (X, M'Last (1)) and then Has_Size (Y, M'Last (2)),
     Post   => Dot (X, Product (M, Y)) = Dot (Transposed_Product (M, X), Y);

   --  X' (M Y) = Y' (M X)
   procedure Lemma_Symmetric_Product (M : Real_Matrix; X, Y : Real_Vector)
   with
     Global => null,
     Pre    =>
       Is_Based (M)
       and then M'Last (1) = M'Last (2)
       and then Is_Symmetric (M)
       and then Has_Size (X, M'Last (1))
       and then Has_Size (Y, M'Last (1)),
     Post   => Dot (X, Product (M, Y)) = Dot (Y, Product (M, X));

   --  A sum is not negative if no term is negative.
   procedure Lemma_No_Negative_Term (X, Y : Real_Vector)
   with
     Global => null,
     Pre    =>
       Is_Based (X)
       and then Has_Size (Y, X'Last)
       and then (for all I in 1 .. X'Last => X (I) * Y (I) >= To_Real (0)),
     Post   => Dot (X, Y) >= To_Real (0);

   --  |D| <= |R| / Factor if Factor * |D|² <= R' D. This needs only |R - Factor * D|² >= 0.
   procedure Lemma_Length (R, D : Real_Vector; Factor : Valid_Big_Real)
   with
     Global => null,
     Pre    =>
       Is_Based (R)
       and then Has_Size (D, R'Last)
       and then Factor > To_Real (0)
       and then Factor * Dot (D, D) <= Dot (R, D),
     Post   => Factor * Factor * Dot (D, D) <= Dot (R, R);

end Theory.Algebra;

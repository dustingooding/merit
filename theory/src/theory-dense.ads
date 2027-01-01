with SPARK.Big_Reals; use SPARK.Big_Reals;

--  Vectors and matrices of real numbers.

package Theory.Dense with SPARK_Mode, Ghost is

   Largest_Size : constant := 2 ** 18;
   subtype Size is Integer range 0 .. Largest_Size;

   type Real_Vector is array (Positive range <>) of Valid_Big_Real;
   type Real_Matrix is array (Positive range <>, Positive range <>) of Valid_Big_Real;

   function Has_Size (X : Real_Vector; Count : Size) return Boolean
   is (X'First = 1 and then X'Last = Count);

   function Has_Size (M : Real_Matrix; Rows, Columns : Size) return Boolean
   is (M'First (1) = 1 and then M'First (2) = 1 and then M'Last (1) = Rows and then M'Last (2) = Columns);

   function Is_Based (X : Real_Vector) return Boolean
   is (X'First = 1 and then X'Last in Size);

   function Is_Based (M : Real_Matrix) return Boolean
   is (M'First (1) = 1 and then M'First (2) = 1 and then M'Last (1) in Size and then M'Last (2) in Size);

   --  The first Count terms of entry Row of M * X.
   function Row_Dot (M : Real_Matrix; Row : Positive; X : Real_Vector; Count : Natural) return Valid_Big_Real
   is (if Count = 0 then To_Real (0) else Row_Dot (M, Row, X, Count - 1) + M (Row, Count) * X (Count))
   with
     Pre                =>
       Is_Based (M)
       and then Is_Based (X)
       and then Row <= M'Last (1)
       and then Count <= M'Last (2)
       and then Count <= X'Last,
     Subprogram_Variant => (Decreases => Count);

   --  The first Count terms of entry Column of M' * X.
   function Column_Dot (M : Real_Matrix; Column : Positive; X : Real_Vector; Count : Natural) return Valid_Big_Real
   is (if Count = 0 then To_Real (0) else Column_Dot (M, Column, X, Count - 1) + M (Count, Column) * X (Count))
   with
     Pre                =>
       Is_Based (M)
       and then Is_Based (X)
       and then Column <= M'Last (2)
       and then Count <= M'Last (1)
       and then Count <= X'Last,
     Subprogram_Variant => (Decreases => Count);

end Theory.Dense;

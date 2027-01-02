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

   --  The first Count terms of X' Y.
   function Dot (X, Y : Real_Vector; Count : Natural) return Valid_Big_Real
   is (if Count = 0 then To_Real (0) else Dot (X, Y, Count - 1) + X (Count) * Y (Count))
   with
     Pre                => Is_Based (X) and then Is_Based (Y) and then Count <= X'Last and then Count <= Y'Last,
     Subprogram_Variant => (Decreases => Count);

   --  X' Y
   function Dot (X, Y : Real_Vector) return Valid_Big_Real
   is (Dot (X, Y, X'Last))
   with Pre => Is_Based (X) and then Has_Size (Y, X'Last);

   --  M X
   function Product (M : Real_Matrix; X : Real_Vector) return Real_Vector
   is ([for Row in 1 .. M'Last (1) => Row_Dot (M, Row, X, X'Last)])
   with
     Pre  => Is_Based (M) and then Has_Size (X, M'Last (2)),
     Post =>
       Has_Size (Product'Result, M'Last (1))
       and then (for all Row in 1 .. M'Last (1) => Product'Result (Row) = Row_Dot (M, Row, X, X'Last));

   --  M' X
   function Transposed_Product (M : Real_Matrix; X : Real_Vector) return Real_Vector
   is ([for Column in 1 .. M'Last (2) => Column_Dot (M, Column, X, X'Last)])
   with
     Pre  => Is_Based (M) and then Has_Size (X, M'Last (1)),
     Post =>
       Has_Size (Transposed_Product'Result, M'Last (2))
       and then (for all Column in 1 .. M'Last (2) =>
                   Transposed_Product'Result (Column) = Column_Dot (M, Column, X, X'Last));

   --  True if Z = X + Factor * Y.
   function Is_Combination (Z, X, Y : Real_Vector; Factor : Valid_Big_Real) return Boolean
   is (for all I in 1 .. X'Last => Z (I) = X (I) + Factor * Y (I))
   with Pre => Is_Based (X) and then Has_Size (Y, X'Last) and then Has_Size (Z, X'Last);

   --  X + Factor * Y
   function Combination (X, Y : Real_Vector; Factor : Valid_Big_Real) return Real_Vector
   is ([for I in 1 .. X'Last => X (I) + Factor * Y (I)])
   with
     Pre  => Is_Based (X) and then Has_Size (Y, X'Last),
     Post =>
       Has_Size (Combination'Result, X'Last) and then Is_Combination (Combination'Result, X, Y, Factor);

   function Difference (X, Y : Real_Vector) return Real_Vector
   is (Combination (X, Y, To_Real (-1)))
   with
     Pre  => Is_Based (X) and then Has_Size (Y, X'Last),
     Post =>
       Has_Size (Difference'Result, X'Last) and then Is_Combination (Difference'Result, X, Y, To_Real (-1));

end Theory.Dense;

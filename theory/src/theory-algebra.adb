package body Theory.Algebra with SPARK_Mode is

   function Is_Symmetric (M : Real_Matrix) return Boolean
   is (for all Row in 1 .. M'Last (1) => (for all Column in 1 .. M'Last (1) => M (Row, Column) = M (Column, Row)));

   --  Linear sums

   procedure Lemma_Dot_Order (X, Y : Real_Vector; Count : Natural)
   with
     Global             => null,
     Pre                => Is_Based (X) and then Has_Size (Y, X'Last) and then Count <= X'Last,
     Post               => Dot (X, Y, Count) = Dot (Y, X, Count),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Dot_Order (X, Y : Real_Vector; Count : Natural) is
   begin
      if Count > 0 then
         Lemma_Dot_Order (X, Y, Count - 1);
      end if;
   end Lemma_Dot_Order;

   procedure Lemma_Dot_Order (X, Y : Real_Vector) is
   begin
      Lemma_Dot_Order (X, Y, X'Last);
   end Lemma_Dot_Order;

   --  One term of a linear sum. The lemma sees only real numbers.
   procedure Lemma_Add_Term (Sum_X, Sum_Y, V, X, Y, Factor : Valid_Big_Real)
   with
     Global => null,
     Post   =>
       Sum_X + Factor * Sum_Y + V * (X + Factor * Y) = Sum_X + V * X + Factor * (Sum_Y + V * Y);

   procedure Lemma_Add_Term (Sum_X, Sum_Y, V, X, Y, Factor : Valid_Big_Real) is null;

   procedure Lemma_Dot_Combination (V, Z, X, Y : Real_Vector; Factor : Valid_Big_Real; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Is_Based (V)
       and then Has_Size (X, V'Last)
       and then Has_Size (Y, V'Last)
       and then Has_Size (Z, V'Last)
       and then Count <= V'Last
       and then Is_Combination (Z, X, Y, Factor),
     Post               => Dot (V, Z, Count) = Dot (V, X, Count) + Factor * Dot (V, Y, Count),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Dot_Combination (V, Z, X, Y : Real_Vector; Factor : Valid_Big_Real; Count : Natural) is
   begin
      if Count > 0 then
         Lemma_Dot_Combination (V, Z, X, Y, Factor, Count - 1);
         Lemma_Add_Term (Dot (V, X, Count - 1), Dot (V, Y, Count - 1), V (Count), X (Count), Y (Count), Factor);
      end if;
   end Lemma_Dot_Combination;

   procedure Lemma_Dot_Combination (V, Z, X, Y : Real_Vector; Factor : Valid_Big_Real) is
   begin
      Lemma_Dot_Combination (V, Z, X, Y, Factor, V'Last);
   end Lemma_Dot_Combination;

   procedure Lemma_Row_Combination
     (M : Real_Matrix; Row : Positive; Z, X, Y : Real_Vector; Factor : Valid_Big_Real; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Is_Based (M)
       and then Row <= M'Last (1)
       and then Has_Size (X, M'Last (2))
       and then Has_Size (Y, M'Last (2))
       and then Has_Size (Z, M'Last (2))
       and then Count <= M'Last (2)
       and then Is_Combination (Z, X, Y, Factor),
     Post               =>
       Row_Dot (M, Row, Z, Count) = Row_Dot (M, Row, X, Count) + Factor * Row_Dot (M, Row, Y, Count),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Row_Combination
     (M : Real_Matrix; Row : Positive; Z, X, Y : Real_Vector; Factor : Valid_Big_Real; Count : Natural) is
   begin
      if Count > 0 then
         Lemma_Row_Combination (M, Row, Z, X, Y, Factor, Count - 1);
         Lemma_Add_Term
           (Row_Dot (M, Row, X, Count - 1),
            Row_Dot (M, Row, Y, Count - 1),
            M (Row, Count),
            X (Count),
            Y (Count),
            Factor);
      end if;
   end Lemma_Row_Combination;

   procedure Lemma_Product_Combination (M : Real_Matrix; Z, X, Y : Real_Vector; Factor : Valid_Big_Real) is
   begin
      for Row in 1 .. M'Last (1) loop
         Lemma_Row_Combination (M, Row, Z, X, Y, Factor, M'Last (2));
         pragma
           Loop_Invariant
             (for all Done in 1 .. Row =>
                Row_Dot (M, Done, Z, M'Last (2))
                = Row_Dot (M, Done, X, M'Last (2)) + Factor * Row_Dot (M, Done, Y, M'Last (2)));
      end loop;
   end Lemma_Product_Combination;

   --  Exchange of a double sum

   --  The sum over the first Columns columns of (M' X)' Y, with only the first Rows rows of M.
   function Sum_By_Columns (M : Real_Matrix; X, Y : Real_Vector; Rows, Columns : Natural) return Valid_Big_Real
   is (if Columns = 0
       then To_Real (0)
       else Sum_By_Columns (M, X, Y, Rows, Columns - 1) + Column_Dot (M, Columns, X, Rows) * Y (Columns))
   with
     Pre                =>
       Is_Based (M)
       and then Has_Size (X, M'Last (1))
       and then Has_Size (Y, M'Last (2))
       and then Rows <= M'Last (1)
       and then Columns <= M'Last (2),
     Subprogram_Variant => (Decreases => Columns);

   procedure Lemma_No_Rows (M : Real_Matrix; X, Y : Real_Vector; Columns : Natural)
   with
     Global             => null,
     Pre                =>
       Is_Based (M)
       and then Has_Size (X, M'Last (1))
       and then Has_Size (Y, M'Last (2))
       and then Columns <= M'Last (2),
     Post               => Sum_By_Columns (M, X, Y, 0, Columns) = To_Real (0),
     Subprogram_Variant => (Decreases => Columns);

   procedure Lemma_No_Rows (M : Real_Matrix; X, Y : Real_Vector; Columns : Natural) is
   begin
      if Columns > 0 then
         Lemma_No_Rows (M, X, Y, Columns - 1);
      end if;
   end Lemma_No_Rows;

   procedure Lemma_Add_Row (M : Real_Matrix; X, Y : Real_Vector; Rows : Positive; Columns : Natural)
   with
     Global             => null,
     Pre                =>
       Is_Based (M)
       and then Has_Size (X, M'Last (1))
       and then Has_Size (Y, M'Last (2))
       and then Rows <= M'Last (1)
       and then Columns <= M'Last (2),
     Post               =>
       Sum_By_Columns (M, X, Y, Rows, Columns)
       = Sum_By_Columns (M, X, Y, Rows - 1, Columns) + X (Rows) * Row_Dot (M, Rows, Y, Columns),
     Subprogram_Variant => (Decreases => Columns);

   procedure Lemma_Add_Row (M : Real_Matrix; X, Y : Real_Vector; Rows : Positive; Columns : Natural) is
   begin
      if Columns > 0 then
         Lemma_Add_Row (M, X, Y, Rows, Columns - 1);
         pragma
           Assert
             (Column_Dot (M, Columns, X, Rows)
                = Column_Dot (M, Columns, X, Rows - 1) + M (Rows, Columns) * X (Rows));
         pragma
           Assert
             (Row_Dot (M, Rows, Y, Columns)
                = Row_Dot (M, Rows, Y, Columns - 1) + M (Rows, Columns) * Y (Columns));
      end if;
   end Lemma_Add_Row;

   procedure Lemma_Sum_By_Rows (M : Real_Matrix; X, Y : Real_Vector; Rows : Natural)
   with
     Global             => null,
     Pre                =>
       Is_Based (M)
       and then Has_Size (X, M'Last (1))
       and then Has_Size (Y, M'Last (2))
       and then Rows <= M'Last (1),
     Post               => Dot (X, Product (M, Y), Rows) = Sum_By_Columns (M, X, Y, Rows, M'Last (2)),
     Subprogram_Variant => (Decreases => Rows);

   procedure Lemma_Sum_By_Rows (M : Real_Matrix; X, Y : Real_Vector; Rows : Natural) is
   begin
      if Rows = 0 then
         Lemma_No_Rows (M, X, Y, M'Last (2));
      else
         Lemma_Sum_By_Rows (M, X, Y, Rows - 1);
         Lemma_Add_Row (M, X, Y, Rows, M'Last (2));
      end if;
   end Lemma_Sum_By_Rows;

   procedure Lemma_Sum_By_Columns (M : Real_Matrix; X, Y : Real_Vector; Columns : Natural)
   with
     Global             => null,
     Pre                =>
       Is_Based (M)
       and then Has_Size (X, M'Last (1))
       and then Has_Size (Y, M'Last (2))
       and then Columns <= M'Last (2),
     Post               =>
       Sum_By_Columns (M, X, Y, M'Last (1), Columns) = Dot (Transposed_Product (M, X), Y, Columns),
     Subprogram_Variant => (Decreases => Columns);

   procedure Lemma_Sum_By_Columns (M : Real_Matrix; X, Y : Real_Vector; Columns : Natural) is
   begin
      if Columns > 0 then
         Lemma_Sum_By_Columns (M, X, Y, Columns - 1);
      end if;
   end Lemma_Sum_By_Columns;

   procedure Lemma_Exchange (M : Real_Matrix; X, Y : Real_Vector) is
   begin
      Lemma_Sum_By_Rows (M, X, Y, M'Last (1));
      Lemma_Sum_By_Columns (M, X, Y, M'Last (2));
   end Lemma_Exchange;

   --  Symmetric matrix

   procedure Lemma_Column_Is_Row (M : Real_Matrix; X : Real_Vector; Index : Positive; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Is_Based (M)
       and then M'Last (1) = M'Last (2)
       and then Is_Symmetric (M)
       and then Has_Size (X, M'Last (1))
       and then Index <= M'Last (1)
       and then Count <= M'Last (1),
     Post               => Column_Dot (M, Index, X, Count) = Row_Dot (M, Index, X, Count),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Column_Is_Row (M : Real_Matrix; X : Real_Vector; Index : Positive; Count : Natural) is
   begin
      if Count > 0 then
         Lemma_Column_Is_Row (M, X, Index, Count - 1);
      end if;
   end Lemma_Column_Is_Row;

   procedure Lemma_Transposed_Is_Product (M : Real_Matrix; X, Y : Real_Vector; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Is_Based (M)
       and then M'Last (1) = M'Last (2)
       and then Is_Symmetric (M)
       and then Has_Size (X, M'Last (1))
       and then Has_Size (Y, M'Last (1))
       and then Count <= M'Last (1),
     Post               => Dot (Transposed_Product (M, X), Y, Count) = Dot (Y, Product (M, X), Count),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Transposed_Is_Product (M : Real_Matrix; X, Y : Real_Vector; Count : Natural) is
   begin
      if Count > 0 then
         Lemma_Transposed_Is_Product (M, X, Y, Count - 1);
         Lemma_Column_Is_Row (M, X, Count, M'Last (1));
      end if;
   end Lemma_Transposed_Is_Product;

   procedure Lemma_Symmetric_Product (M : Real_Matrix; X, Y : Real_Vector) is
   begin
      Lemma_Exchange (M, X, Y);
      Lemma_Transposed_Is_Product (M, X, Y, M'Last (1));
   end Lemma_Symmetric_Product;

   --  Inequalities

   procedure Lemma_No_Negative_Term (X, Y : Real_Vector) is
   begin
      for Count in 1 .. X'Last loop
         pragma Loop_Invariant (Dot (X, Y, Count - 1) >= To_Real (0));
      end loop;
   end Lemma_No_Negative_Term;

   --  |R - Factor * D|² >= 0
   procedure Lemma_Square (R, D : Real_Vector; Factor : Valid_Big_Real; Count : Natural)
   with
     Global             => null,
     Pre                => Is_Based (R) and then Has_Size (D, R'Last) and then Count <= R'Last,
     Post               =>
       Dot (R, R, Count) - To_Real (2) * (Factor * Dot (R, D, Count)) + Factor * Factor * Dot (D, D, Count)
       >= To_Real (0),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Square (R, D : Real_Vector; Factor : Valid_Big_Real; Count : Natural) is
   begin
      if Count > 0 then
         Lemma_Square (R, D, Factor, Count - 1);
         declare
            Term : constant Valid_Big_Real := R (Count) - Factor * D (Count);
         begin
            pragma Assert (Term * Term >= To_Real (0));
            pragma
              Assert
                (Term * Term
                   = R (Count) * R (Count)
                     - To_Real (2) * (Factor * (R (Count) * D (Count)))
                     + Factor * Factor * (D (Count) * D (Count)));
         end;
      end if;
   end Lemma_Square;

   procedure Lemma_Length (R, D : Real_Vector; Factor : Valid_Big_Real) is
   begin
      Lemma_Square (R, D, Factor, R'Last);
      pragma Assert (Factor * (Factor * Dot (D, D)) <= Factor * Dot (R, D));
   end Lemma_Length;

end Theory.Algebra;

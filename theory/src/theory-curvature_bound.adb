with Theory.Algebra; use Theory.Algebra;

package body Theory.Curvature_Bound with SPARK_Mode is

   function Deviates_Within (H, L : Real_Matrix; Shift, Bound : Valid_Big_Real) return Boolean
   is (for all Row in 1 .. L'Last (1) =>
         (for all Column in 1 .. L'Last (1) => abs Deviation (H, L, Shift, Row, Column) <= Bound));

   function Has_Block (H, Block : Real_Matrix; Weight : Valid_Big_Real) return Boolean
   is (for all Row in 1 .. H'Last (1) =>
         (for all Column in 1 .. H'Last (1) =>
            H (Row, Column)
            = (if Row <= Block'Last (1) and then Column <= Block'Last (1)
               then Block (Row, Column)
               elsif Row = Column
               then Weight
               else To_Real (0))));

   --  Real numbers. These lemmas do not see the matrices.

   --  Deviation * X * Y >= -Bound * (X² + Y²) / 2 if |Deviation| <= Bound.
   procedure Lemma_Small_Entry (Deviation, Bound, X, Y : Valid_Big_Real)
   with
     Global => null,
     Pre    => abs Deviation <= Bound,
     Post   => Deviation * (X * Y) >= -(Bound * (X * X + Y * Y) / To_Real (2));

   procedure Lemma_Small_Entry (Deviation, Bound, X, Y : Valid_Big_Real) is
      Half : constant Valid_Big_Real := (X * X + Y * Y) / To_Real (2);
   begin
      pragma Assert ((X + Y) * (X + Y) >= To_Real (0));
      pragma Assert ((X - Y) * (X - Y) >= To_Real (0));
      pragma Assert ((X + Y) * (X + Y) = To_Real (2) * (Half + X * Y));
      pragma Assert ((X - Y) * (X - Y) = To_Real (2) * (Half - X * Y));
      pragma Assert ((Bound + Deviation) * (Half + X * Y) >= To_Real (0));
      pragma Assert ((Bound - Deviation) * (Half - X * Y) >= To_Real (0));
      pragma
        Assert
          ((Bound + Deviation) * (Half + X * Y) + (Bound - Deviation) * (Half - X * Y)
             = To_Real (2) * (Bound * Half + Deviation * (X * Y)));
   end Lemma_Small_Entry;

   --  One more term of X * (row of H) V. Entry_H = Diagonal + Square + Deviation. The New_ sums are parameters, so that
   --  the postcondition has the same form as the contracts that use it.
   procedure Lemma_Add_Entry
     (X, Y, Entry_H, Diagonal, Square, Bound             : Valid_Big_Real;
      Sum_H, Sum_Diagonal, Sum_Square, Sum_Bound         : Valid_Big_Real;
      New_Sum_H, New_Diagonal, New_Square, New_Sum_Bound : Valid_Big_Real)
   with
     Global => null,
     Pre    =>
       abs (Entry_H - Diagonal - Square) <= Bound
       and then X * Sum_H >= X * Sum_Diagonal + X * Sum_Square - Bound * Sum_Bound / To_Real (2)
       and then New_Sum_H = Sum_H + Entry_H * Y
       and then New_Diagonal = Sum_Diagonal + Diagonal * Y
       and then New_Square = Sum_Square + Square * Y
       and then New_Sum_Bound = Sum_Bound + X * X + Y * Y,
     Post   => X * New_Sum_H >= X * New_Diagonal + X * New_Square - Bound * New_Sum_Bound / To_Real (2);

   procedure Lemma_Add_Entry
     (X, Y, Entry_H, Diagonal, Square, Bound             : Valid_Big_Real;
      Sum_H, Sum_Diagonal, Sum_Square, Sum_Bound         : Valid_Big_Real;
      New_Sum_H, New_Diagonal, New_Square, New_Sum_Bound : Valid_Big_Real)
   is
      Deviation : constant Valid_Big_Real := Entry_H - Diagonal - Square;
   begin
      Lemma_Small_Entry (Deviation, Bound, X, Y);
      pragma Assert (X * (Entry_H * Y) = X * (Diagonal * Y) + X * (Square * Y) + Deviation * (X * Y));
      pragma Assert (X * New_Sum_H = X * Sum_H + X * (Entry_H * Y));
      pragma Assert (X * New_Diagonal = X * Sum_Diagonal + X * (Diagonal * Y));
      pragma Assert (X * New_Square = X * Sum_Square + X * (Square * Y));
      pragma
        Assert
          (Bound * New_Sum_Bound / To_Real (2)
             = Bound * Sum_Bound / To_Real (2) + Bound * (X * X + Y * Y) / To_Real (2));
   end Lemma_Add_Entry;

   --  One more row of V' H V. Sum_Bound is the sum of the terms Row_Bound of the rows.
   procedure Lemma_Add_Row
     (X, Row_H, Row_Square, Shift, Bound, Row_Bound    : Valid_Big_Real;
      Sum_H, Sum_Length, Sum_Square, Sum_Bound         : Valid_Big_Real;
      New_Sum_H, New_Length, New_Square, New_Sum_Bound : Valid_Big_Real)
   with
     Global => null,
     Pre    =>
       X * Row_H >= X * (Shift * X) + X * Row_Square - Bound * Row_Bound / To_Real (2)
       and then Sum_H >= Shift * Sum_Length + Sum_Square - Bound * Sum_Bound / To_Real (2)
       and then New_Sum_H = Sum_H + X * Row_H
       and then New_Length = Sum_Length + X * X
       and then New_Square = Sum_Square + X * Row_Square
       and then New_Sum_Bound = Sum_Bound + Row_Bound,
     Post   => New_Sum_H >= Shift * New_Length + New_Square - Bound * New_Sum_Bound / To_Real (2);

   procedure Lemma_Add_Row
     (X, Row_H, Row_Square, Shift, Bound, Row_Bound    : Valid_Big_Real;
      Sum_H, Sum_Length, Sum_Square, Sum_Bound         : Valid_Big_Real;
      New_Sum_H, New_Length, New_Square, New_Sum_Bound : Valid_Big_Real) is
   begin
      pragma Assert (Shift * New_Length = Shift * Sum_Length + X * (Shift * X));
      pragma
        Assert
          (Bound * New_Sum_Bound / To_Real (2)
             = Bound * Sum_Bound / To_Real (2) + Bound * Row_Bound / To_Real (2));
   end Lemma_Add_Row;

   --  (Count + 1) * Value = Count * Value + Value
   procedure Lemma_Next_Multiple (Count : Natural; Value : Valid_Big_Real)
   with Global => null, Pre => Count < Size'Last, Post => To_Real (Count + 1) * Value = To_Real (Count) * Value + Value;

   procedure Lemma_Next_Multiple (Count : Natural; Value : Valid_Big_Real) is
   begin
      pragma Assert (To_Real (Count + 1) = To_Real (Count) + To_Real (1));
   end Lemma_Next_Multiple;

   --  Theorem 3

   --  The first Count terms of a row of (Shift * I) V.
   function Diagonal_Part (Shift : Valid_Big_Real; V : Real_Vector; Row, Count : Natural) return Valid_Big_Real
   is (if Row <= Count then Shift * V (Row) else To_Real (0))
   with Pre => Is_Based (V) and then Row in 1 .. V'Last and then Count <= V'Last;

   --  The sum of V (Row)² + V (Column)² for the first Count columns. It bounds a row of E.
   function Pair_Squares (V : Real_Vector; Row, Count : Natural) return Valid_Big_Real
   is (To_Real (Count) * (V (Row) * V (Row)) + Dot (V, V, Count))
   with Pre => Is_Based (V) and then Row in 1 .. V'Last and then Count <= V'Last;

   --  The first Count entries of a row of H, as the sum of Shift * I, L L' and E.
   procedure Lemma_Row_Curvature
     (H, L : Real_Matrix; Shift, Bound : Valid_Big_Real; V : Real_Vector; Row : Positive; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Is_Based (L)
       and then L'Last (1) = L'Last (2)
       and then Has_Size (H, L'Last (1), L'Last (1))
       and then Has_Size (V, L'Last (1))
       and then Deviates_Within (H, L, Shift, Bound)
       and then Row <= V'Last
       and then Count <= V'Last,
     Post               =>
       V (Row) * Row_Dot (H, Row, V, Count)
       >= V (Row) * Diagonal_Part (Shift, V, Row, Count)
          + V (Row) * Dot (Product (L, Row_Of (L, Row)), V, Count)
          - Bound * Pair_Squares (V, Row, Count) / To_Real (2),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Row_Curvature
     (H, L : Real_Matrix; Shift, Bound : Valid_Big_Real; V : Real_Vector; Row : Positive; Count : Natural)
   is
      Squares : constant Real_Vector := Product (L, Row_Of (L, Row));
   begin
      if Count = 0 then
         pragma Assert (Pair_Squares (V, Row, Count) = To_Real (0));
         pragma Assert (Dot (Squares, V, Count) = To_Real (0));
      else
         Lemma_Row_Curvature (H, L, Shift, Bound, V, Row, Count - 1);
         pragma Assert (abs Deviation (H, L, Shift, Row, Count) <= Bound);
         pragma Assert (Squares (Count) = Square_Entry (L, Row, Count));
         Lemma_Next_Multiple (Count - 1, V (Row) * V (Row));
         Lemma_Add_Entry
           (X             => V (Row),
            Y             => V (Count),
            Entry_H       => H (Row, Count),
            Diagonal      => (if Row = Count then Shift else To_Real (0)),
            Square        => Squares (Count),
            Bound         => Bound,
            Sum_H         => Row_Dot (H, Row, V, Count - 1),
            Sum_Diagonal  => Diagonal_Part (Shift, V, Row, Count - 1),
            Sum_Square    => Dot (Squares, V, Count - 1),
            Sum_Bound     => Pair_Squares (V, Row, Count - 1),
            New_Sum_H     => Row_Dot (H, Row, V, Count),
            New_Diagonal  => Diagonal_Part (Shift, V, Row, Count),
            New_Square    => Dot (Squares, V, Count),
            New_Sum_Bound => Pair_Squares (V, Row, Count));
      end if;
   end Lemma_Row_Curvature;

   procedure Lemma_Row_Of (M : Real_Matrix; Row : Positive; X : Real_Vector; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Is_Based (M) and then Has_Size (X, M'Last (2)) and then Row <= M'Last (1) and then Count <= M'Last (2),
     Post               => Dot (X, Row_Of (M, Row), Count) = Row_Dot (M, Row, X, Count),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Row_Of (M : Real_Matrix; Row : Positive; X : Real_Vector; Count : Natural) is
   begin
      if Count > 0 then
         Lemma_Row_Of (M, Row, X, Count - 1);
      end if;
   end Lemma_Row_Of;

   --  A row of (L L') V is the same row of L (L' V).
   procedure Lemma_Square_Row (L : Real_Matrix; V : Real_Vector; Row : Positive)
   with
     Global => null,
     Pre    => Is_Based (L) and then Has_Size (V, L'Last (1)) and then Row <= L'Last (1),
     Post   =>
       Dot (Product (L, Row_Of (L, Row)), V) = Row_Dot (L, Row, Transposed_Product (L, V), L'Last (2));

   procedure Lemma_Square_Row (L : Real_Matrix; V : Real_Vector; Row : Positive) is
   begin
      Lemma_Dot_Order (Product (L, Row_Of (L, Row)), V);
      Lemma_Exchange (L, V, Row_Of (L, Row));
      Lemma_Row_Of (L, Row, Transposed_Product (L, V), L'Last (2));
   end Lemma_Square_Row;

   procedure Lemma_Curvature_Of_Rows
     (H, L : Real_Matrix; Shift, Bound : Valid_Big_Real; V : Real_Vector; Rows : Natural)
   with
     Global             => null,
     Pre                =>
       Is_Based (L)
       and then L'Last (1) = L'Last (2)
       and then Has_Size (H, L'Last (1), L'Last (1))
       and then Has_Size (V, L'Last (1))
       and then Deviates_Within (H, L, Shift, Bound)
       and then Rows <= V'Last,
     Post               =>
       Dot (V, Product (H, V), Rows)
       >= Shift * Dot (V, V, Rows)
          + Dot (V, Product (L, Transposed_Product (L, V)), Rows)
          - Bound * (To_Real (V'Last) * Dot (V, V, Rows) + To_Real (Rows) * Dot (V, V)) / To_Real (2),
     Subprogram_Variant => (Decreases => Rows);

   procedure Lemma_Curvature_Of_Rows
     (H, L : Real_Matrix; Shift, Bound : Valid_Big_Real; V : Real_Vector; Rows : Natural)
   is
      H_V     : constant Real_Vector := Product (H, V);
      Squares : constant Real_Vector := Product (L, Transposed_Product (L, V));
   begin
      if Rows > 0 then
         Lemma_Curvature_Of_Rows (H, L, Shift, Bound, V, Rows - 1);
         Lemma_Row_Curvature (H, L, Shift, Bound, V, Rows, V'Last);
         Lemma_Square_Row (L, V, Rows);
         Lemma_Next_Multiple (Rows - 1, Dot (V, V));
         Lemma_Add_Row
           (X             => V (Rows),
            Row_H         => H_V (Rows),
            Row_Square    => Squares (Rows),
            Shift         => Shift,
            Bound         => Bound,
            Row_Bound     => Pair_Squares (V, Rows, V'Last),
            Sum_H         => Dot (V, H_V, Rows - 1),
            Sum_Length    => Dot (V, V, Rows - 1),
            Sum_Square    => Dot (V, Squares, Rows - 1),
            Sum_Bound     => To_Real (V'Last) * Dot (V, V, Rows - 1) + To_Real (Rows - 1) * Dot (V, V),
            New_Sum_H     => Dot (V, H_V, Rows),
            New_Length    => Dot (V, V, Rows),
            New_Square    => Dot (V, Squares, Rows),
            New_Sum_Bound => To_Real (V'Last) * Dot (V, V, Rows) + To_Real (Rows) * Dot (V, V));
      end if;
   end Lemma_Curvature_Of_Rows;

   procedure Lemma_No_Negative_Square (X : Real_Vector)
   with Global => null, Pre => Is_Based (X), Post => Dot (X, X) >= To_Real (0);

   procedure Lemma_No_Negative_Square (X : Real_Vector) is
   begin
      Lemma_No_Negative_Term (X, X);
   end Lemma_No_Negative_Square;

   procedure Theorem_3 (H, L : Real_Matrix; Shift, Bound : Valid_Big_Real; V : Real_Vector) is
      Projection : constant Real_Vector := Transposed_Product (L, V);
   begin
      Lemma_Curvature_Of_Rows (H, L, Shift, Bound, V, V'Last);

      --  V' L L' V = |L' V|² >= 0
      Lemma_Exchange (L, V, Projection);
      Lemma_No_Negative_Square (Projection);
   end Theorem_3;

   --  Inputs and slacks

   --  A row of H V for an input has only the terms of the block.
   procedure Lemma_Input_Row
     (H, Block : Real_Matrix; Weight : Valid_Big_Real; V, Inputs : Real_Vector; Row : Positive; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Is_Based (V)
       and then Has_Size (H, V'Last, V'Last)
       and then Is_Based (Inputs)
       and then Inputs'Last <= V'Last
       and then Has_Size (Block, Inputs'Last, Inputs'Last)
       and then Has_Block (H, Block, Weight)
       and then (for all Input in 1 .. Inputs'Last => Inputs (Input) = V (Input))
       and then Row <= Inputs'Last
       and then Count <= V'Last,
     Post               =>
       Row_Dot (H, Row, V, Count) = Row_Dot (Block, Row, Inputs, Integer'Min (Count, Inputs'Last)),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Input_Row
     (H, Block : Real_Matrix; Weight : Valid_Big_Real; V, Inputs : Real_Vector; Row : Positive; Count : Natural) is
   begin
      if Count > 0 then
         Lemma_Input_Row (H, Block, Weight, V, Inputs, Row, Count - 1);
      end if;
   end Lemma_Input_Row;

   --  A row of H V for a slack has only the term of the diagonal.
   procedure Lemma_Slack_Row
     (H, Block : Real_Matrix; Weight : Valid_Big_Real; V : Real_Vector; Row : Positive; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Is_Based (V)
       and then Has_Size (H, V'Last, V'Last)
       and then Is_Based (Block)
       and then Block'Last (1) = Block'Last (2)
       and then Block'Last (1) < Row
       and then Row <= V'Last
       and then Count <= V'Last
       and then Has_Block (H, Block, Weight),
     Post               => Row_Dot (H, Row, V, Count) = (if Row <= Count then Weight * V (Row) else To_Real (0)),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Slack_Row
     (H, Block : Real_Matrix; Weight : Valid_Big_Real; V : Real_Vector; Row : Positive; Count : Natural) is
   begin
      if Count > 0 then
         Lemma_Slack_Row (H, Block, Weight, V, Row, Count - 1);
      end if;
   end Lemma_Slack_Row;

   --  The first rows of V' H V are those of the block.
   procedure Lemma_Input_Rows
     (H, Block : Real_Matrix; Weight : Valid_Big_Real; V, Inputs : Real_Vector; Rows : Natural)
   with
     Global             => null,
     Pre                =>
       Is_Based (V)
       and then Has_Size (H, V'Last, V'Last)
       and then Is_Based (Inputs)
       and then Inputs'Last <= V'Last
       and then Has_Size (Block, Inputs'Last, Inputs'Last)
       and then Has_Block (H, Block, Weight)
       and then (for all Input in 1 .. Inputs'Last => Inputs (Input) = V (Input))
       and then Rows <= Inputs'Last,
     Post               =>
       Dot (V, Product (H, V), Rows) = Dot (Inputs, Product (Block, Inputs), Rows)
       and then Dot (V, V, Rows) = Dot (Inputs, Inputs, Rows),
     Subprogram_Variant => (Decreases => Rows);

   procedure Lemma_Input_Rows
     (H, Block : Real_Matrix; Weight : Valid_Big_Real; V, Inputs : Real_Vector; Rows : Natural) is
   begin
      if Rows > 0 then
         Lemma_Input_Rows (H, Block, Weight, V, Inputs, Rows - 1);
         Lemma_Input_Row (H, Block, Weight, V, Inputs, Rows, V'Last);
      end if;
   end Lemma_Input_Rows;

   --  One more slack. The lemma sees only real numbers.
   procedure Lemma_Add_Slack (X, Weight, Curvature, Sum_H, Sum_Length : Valid_Big_Real)
   with
     Global => null,
     Pre    => Curvature <= Weight and then Curvature * Sum_Length <= Sum_H,
     Post   => Curvature * (Sum_Length + X * X) <= Sum_H + X * (Weight * X);

   procedure Lemma_Add_Slack (X, Weight, Curvature, Sum_H, Sum_Length : Valid_Big_Real) is
   begin
      pragma Assert (X * X >= To_Real (0));
      pragma Assert ((Weight - Curvature) * (X * X) >= To_Real (0));
   end Lemma_Add_Slack;

   --  The slacks do not change the inequality of the first rows.
   procedure Lemma_Slack_Rows
     (H, Block : Real_Matrix; Weight, Curvature : Valid_Big_Real; V : Real_Vector; Rows : Natural)
   with
     Global             => null,
     Pre                =>
       Is_Based (V)
       and then Has_Size (H, V'Last, V'Last)
       and then Is_Based (Block)
       and then Block'Last (1) = Block'Last (2)
       and then Rows in Block'Last (1) .. V'Last
       and then Has_Block (H, Block, Weight)
       and then Curvature <= Weight
       and then Curvature * Dot (V, V, Block'Last (1)) <= Dot (V, Product (H, V), Block'Last (1)),
     Post               => Curvature * Dot (V, V, Rows) <= Dot (V, Product (H, V), Rows),
     Subprogram_Variant => (Decreases => Rows);

   procedure Lemma_Slack_Rows
     (H, Block : Real_Matrix; Weight, Curvature : Valid_Big_Real; V : Real_Vector; Rows : Natural)
   is
      H_V : constant Real_Vector := Product (H, V);
   begin
      if Rows > Block'Last (1) then
         Lemma_Slack_Rows (H, Block, Weight, Curvature, V, Rows - 1);
         Lemma_Slack_Row (H, Block, Weight, V, Rows, V'Last);
         Lemma_Add_Slack (V (Rows), Weight, Curvature, Dot (V, H_V, Rows - 1), Dot (V, V, Rows - 1));
      end if;
   end Lemma_Slack_Rows;

   procedure Lemma_Block_Curvature (H, Block : Real_Matrix; Weight, Curvature : Valid_Big_Real; V : Real_Vector) is
      Input_Count : constant Size := Block'Last (1);
   begin
      Lemma_Input_Rows (H, Block, Weight, V, V (1 .. Input_Count), Input_Count);
      Lemma_Slack_Rows (H, Block, Weight, Curvature, V, V'Last);
   end Lemma_Block_Curvature;

end Theory.Curvature_Bound;

package body Merit.Factor_Facts with SPARK_Mode is

   --  Changes of L

   function Changes_Only_Row (Before, After : Matrix; Row : Positive) return Boolean
   is (for all Other in After'Range (1) =>
         (for all Index in After'Range (2) =>
            (if Other /= Row then After (Other, Index) = Before (Other, Index))));

   procedure Lemma_No_Change (L : Matrix; Row : Positive) is null;

   procedure Lemma_Changed_Entry (Before, After : Matrix; Row, Column : Positive) is null;

   procedure Lemma_Changes_In_Row (First, Second, Third : Matrix; Row : Positive) is null;

   --  Scalar products of rows

   procedure Lemma_Partial_Norm (L : Matrix; Row : Positive; Part, Count : Natural) is
   begin
      for Index in 1 .. Part loop
         pragma Assert (Real (L (Row, Index)) * Real (L (Row, Index)) >= To_Real (0));
         pragma Loop_Invariant (Exact.Row_Product (L, Row, Row, Index) >= To_Real (0));
      end loop;
      for Index in Part + 1 .. Count loop
         pragma Assert (Real (L (Row, Index)) * Real (L (Row, Index)) >= To_Real (0));
         pragma Loop_Invariant (Exact.Row_Product (L, Row, Row, Part) <= Exact.Row_Product (L, Row, Row, Index));
      end loop;
   end Lemma_Partial_Norm;

   procedure Lemma_Same_Product (Before, After : Matrix; Left, Right : Positive; Count : Natural)
   with
     Global => null,
     Pre    =>
       Same_Shape (Before, After)
       and then Left <= After'Last (1)
       and then Right <= After'Last (1)
       and then Count <= After'Last (2)
       and then (for all Column in 1 .. Count => Before (Left, Column) = After (Left, Column))
       and then (for all Column in 1 .. Count => Before (Right, Column) = After (Right, Column)),
     Post   => Exact.Row_Product (Before, Left, Right, Count) = Exact.Row_Product (After, Left, Right, Count);

   procedure Lemma_Same_Product (Before, After : Matrix; Left, Right : Positive; Count : Natural) is
   begin
      for Column in 1 .. Count loop
         pragma Loop_Invariant
           (Exact.Row_Product (Before, Left, Right, Column) = Exact.Row_Product (After, Left, Right, Column));
      end loop;
   end Lemma_Same_Product;

   procedure Lemma_Product_Before_Entry (Before, After : Matrix; Row, Column, Other : Positive) is
   begin
      Lemma_Same_Product (Before, After, Row, Other, Column - 1);
   end Lemma_Product_Before_Entry;

   --  Norms

   function Holds_Norm (L : Matrix; Norm : Enclosure; Row : Positive) return Boolean
   is (Contains (Norm, Exact.Row_Product (L, Row, Row, Row)) and then Is_Within (Norm, Steps (Row)))
   with Pre => Is_Square (L) and then Row <= L'Last (1);

   function Holds_Norms (L : Matrix; Row_Norms : Enclosure_Vector; Rows : Natural) return Boolean
   is (Rows = 0 or else (Holds_Norms (L, Row_Norms, Rows - 1) and then Holds_Norm (L, Row_Norms (Rows), Rows)));

   procedure Lemma_No_Norms (L : Matrix; Row_Norms : Enclosure_Vector) is null;

   procedure Lemma_Norm (L : Matrix; Row_Norms : Enclosure_Vector; Rows, Row : Positive) is
   begin
      if Row < Rows then
         Lemma_Norm (L, Row_Norms, Rows - 1, Row);
      end if;
   end Lemma_Norm;

   --  The norms of the first Rows rows depend only on these rows.
   procedure Lemma_Same_Norms (Before, After : Matrix; Norms_Before, Norms_After : Enclosure_Vector; Rows : Natural)
   with
     Global             => null,
     Subprogram_Variant => (Decreases => Rows),
     Pre                =>
       Same_Shape (Before, After)
       and then Norms_Before'First = 1
       and then Norms_Before'Last = After'Last (1)
       and then Norms_After'First = 1
       and then Norms_After'Last = After'Last (1)
       and then Rows <= After'Last (1)
       and then (for all Row in 1 .. Rows =>
                   (for all Column in 1 .. Row => Before (Row, Column) = After (Row, Column)))
       and then (for all Row in 1 .. Rows => Norms_Before (Row) = Norms_After (Row))
       and then Holds_Norms (Before, Norms_Before, Rows),
     Post               => Holds_Norms (After, Norms_After, Rows);

   procedure Lemma_Same_Norms (Before, After : Matrix; Norms_Before, Norms_After : Enclosure_Vector; Rows : Natural) is
   begin
      if Rows > 0 then
         Lemma_Same_Norms (Before, After, Norms_Before, Norms_After, Rows - 1);
         Lemma_Same_Product (Before, After, Rows, Rows, Rows);
         pragma Assert (Holds_Norm (After, Norms_After (Rows), Rows));
      end if;
   end Lemma_Same_Norms;

   procedure Lemma_Norms_After_Change (Before, After : Matrix; Row_Norms : Enclosure_Vector; Row : Positive) is
   begin
      Lemma_Same_Norms (Before, After, Row_Norms, Row_Norms, Row - 1);
   end Lemma_Norms_After_Change;

   procedure Lemma_Next_Norm (L : Matrix; Before, After : Enclosure_Vector; Row : Positive) is
   begin
      Lemma_Same_Norms (L, L, Before, After, Row - 1);
   end Lemma_Next_Norm;

   --  Deviations

   function Is_Small_Deviation
     (Hessian, L : Matrix; Claim : Factor; Row, Column : Positive; Largest : Bound) return Boolean
   is (abs Exact.Deviation (Hessian, L, Claim, Row, Column) <= Real (Largest))
   with Pre => Same_Shape (Hessian, L) and then Row <= L'Last (1) and then Column <= Row;

   function Row_Deviates_Within
     (Hessian, L : Matrix; Claim : Factor; Row : Positive; Count : Natural; Largest : Bound) return Boolean
   is (Count = 0
       or else (Row_Deviates_Within (Hessian, L, Claim, Row, Count - 1, Largest)
                and then Is_Small_Deviation (Hessian, L, Claim, Row, Count, Largest)));

   function Deviates_Within (Hessian, L : Matrix; Claim : Factor; Rows : Natural; Largest : Bound) return Boolean
   is (Rows = 0
       or else (Deviates_Within (Hessian, L, Claim, Rows - 1, Largest)
                and then Row_Deviates_Within (Hessian, L, Claim, Rows, Rows, Largest)));

   procedure Lemma_No_Row_Deviations (Hessian, L : Matrix; Claim : Factor; Row : Positive; Largest : Bound) is null;

   --  The first Count deviations of a row depend only on the first Count columns.
   procedure Lemma_Same_Deviations
     (Hessian, Before, After : Matrix; Claim : Factor; Row : Positive; Count : Natural; Smaller, Larger : Bound)
   with
     Global             => null,
     Subprogram_Variant => (Decreases => Count),
     Pre                =>
       Same_Shape (Hessian, Before)
       and then Same_Shape (Hessian, After)
       and then Row <= After'Last (1)
       and then Count <= Row
       and then (for all Other in 1 .. Row =>
                   (for all Column in 1 .. Count => Before (Other, Column) = After (Other, Column)))
       and then Real (Smaller) <= Real (Larger)
       and then Row_Deviates_Within (Hessian, Before, Claim, Row, Count, Smaller),
     Post               => Row_Deviates_Within (Hessian, After, Claim, Row, Count, Larger);

   procedure Lemma_Same_Deviations
     (Hessian, Before, After : Matrix; Claim : Factor; Row : Positive; Count : Natural; Smaller, Larger : Bound) is
   begin
      if Count > 0 then
         Lemma_Same_Deviations (Hessian, Before, After, Claim, Row, Count - 1, Smaller, Larger);
         Lemma_Same_Product (Before, After, Row, Count, Count);
         pragma Assert (Is_Small_Deviation (Hessian, After, Claim, Row, Count, Larger));
      end if;
   end Lemma_Same_Deviations;

   procedure Lemma_Next_Entry
     (Hessian, Before, After : Matrix; Claim : Factor; Row, Column : Positive; Smaller, Larger : Bound) is
   begin
      Lemma_Same_Deviations (Hessian, Before, After, Claim, Row, Column - 1, Smaller, Larger);
   end Lemma_Next_Entry;

   procedure Lemma_No_Deviations (Hessian, L : Matrix; Claim : Factor; Largest : Bound) is null;

   --  The deviations of the first Rows rows depend only on these rows.
   procedure Lemma_Same_Rows
     (Hessian, Before, After : Matrix; Claim : Factor; Rows : Natural; Smaller, Larger : Bound)
   with
     Global             => null,
     Subprogram_Variant => (Decreases => Rows),
     Pre                =>
       Same_Shape (Hessian, Before)
       and then Same_Shape (Hessian, After)
       and then Rows <= After'Last (1)
       and then (for all Row in 1 .. Rows =>
                   (for all Column in 1 .. Rows => Before (Row, Column) = After (Row, Column)))
       and then Real (Smaller) <= Real (Larger)
       and then Deviates_Within (Hessian, Before, Claim, Rows, Smaller),
     Post               => Deviates_Within (Hessian, After, Claim, Rows, Larger);

   procedure Lemma_Same_Rows
     (Hessian, Before, After : Matrix; Claim : Factor; Rows : Natural; Smaller, Larger : Bound) is
   begin
      if Rows > 0 then
         Lemma_Same_Rows (Hessian, Before, After, Claim, Rows - 1, Smaller, Larger);
         Lemma_Same_Deviations (Hessian, Before, After, Claim, Rows, Rows, Smaller, Larger);
      end if;
   end Lemma_Same_Rows;

   procedure Lemma_Next_Row
     (Hessian, Before, After : Matrix; Claim : Factor; Row : Positive; Smaller, Larger : Bound) is
   begin
      Lemma_Same_Rows (Hessian, Before, After, Claim, Row - 1, Smaller, Larger);
   end Lemma_Next_Row;

   --  Result

   procedure Lemma_Order (Factor, Smaller, Larger : Big_Real) is null;

   --  One deviation of a row

   procedure Lemma_Deviation
     (Hessian, L : Matrix; Claim : Factor; Row, Column : Positive; Count : Positive; Largest : Bound)
   with
     Global             => null,
     Subprogram_Variant => (Decreases => Count),
     Pre                =>
       Same_Shape (Hessian, L)
       and then Row <= L'Last (1)
       and then Count <= Row
       and then Column <= Count
       and then Row_Deviates_Within (Hessian, L, Claim, Row, Count, Largest),
     Post               => abs Exact.Deviation (Hessian, L, Claim, Row, Column) <= Real (Largest);

   procedure Lemma_Deviation
     (Hessian, L : Matrix; Claim : Factor; Row, Column : Positive; Count : Positive; Largest : Bound) is
   begin
      if Column < Count then
         Lemma_Deviation (Hessian, L, Claim, Row, Column, Count - 1, Largest);
      end if;
   end Lemma_Deviation;

   procedure Lemma_Row (Hessian, L : Matrix; Claim : Factor; Row, Rows : Positive; Largest : Bound)
   with
     Global             => null,
     Subprogram_Variant => (Decreases => Rows),
     Pre                =>
       Same_Shape (Hessian, L)
       and then Rows <= L'Last (1)
       and then Row <= Rows
       and then Deviates_Within (Hessian, L, Claim, Rows, Largest),
     Post               => Row_Deviates_Within (Hessian, L, Claim, Row, Row, Largest);

   procedure Lemma_Row (Hessian, L : Matrix; Claim : Factor; Row, Rows : Positive; Largest : Bound) is
   begin
      if Row < Rows then
         Lemma_Row (Hessian, L, Claim, Row, Rows - 1, Largest);
      end if;
   end Lemma_Row;

   procedure Lemma_Shows_Curvature
     (Given : Problem; L : Matrix; Claim : Factor; Largest, Curvature : Bound)
   is
      Count : constant Big_Real := To_Real (Given.Input_Count);
      Loss  : constant Big_Real := Real (Claim) - Real (Curvature);
   begin
      for Row in 1 .. Given.Input_Count loop
         Lemma_Row (Given.Hessian, L, Claim, Row, Given.Input_Count, Largest);
         for Column in 1 .. Row loop
            Lemma_Deviation (Given.Hessian, L, Claim, Row, Column, Row, Largest);
            Lemma_Order (Count, abs Exact.Deviation (Given.Hessian, L, Claim, Row, Column), Real (Largest));
            pragma Loop_Invariant
              (for all Index in 1 .. Column =>
                 Count * abs Exact.Deviation (Given.Hessian, L, Claim, Row, Index) <= Loss);
         end loop;
         pragma Loop_Invariant
           (for all Other in 1 .. Row =>
              (for all Column in 1 .. Other =>
                 Count * abs Exact.Deviation (Given.Hessian, L, Claim, Other, Column) <= Loss));
      end loop;
   end Lemma_Shows_Curvature;

end Merit.Factor_Facts;

with Theory.Curvature_Bound; use Theory.Curvature_Bound;

package body Theory.Curvature_Connection with SPARK_Mode is

   procedure Lemma_Hessian_Is_Symmetric (Given : Problem) is null;

   --  The Hessian of the inputs.
   function Input_Hessian (Given : Problem) return Real_Matrix
   is ([for Row in 1 .. Given.Input_Count =>
          [for Column in 1 .. Given.Input_Count => Hessian_Entry (Given, Row, Column)]])
   with
     Post =>
       Has_Size (Input_Hessian'Result, Given.Input_Count, Given.Input_Count)
       and then (for all Row in 1 .. Given.Input_Count =>
                   (for all Column in 1 .. Given.Input_Count =>
                      Input_Hessian'Result (Row, Column) = Hessian_Entry (Given, Row, Column)));

   function Is_Square (L : Matrix) return Boolean
   is (L'First (1) = 1
       and then L'First (2) = 1
       and then L'Last (1) = L'Last (2)
       and then L'Last (1) in Merit.Problems.Size);

   --  Merit.Exact uses only the lower triangle of L. The entries above the diagonal are zero here.
   function Lower_Triangle (L : Matrix) return Real_Matrix
   is ([for Row in 1 .. L'Last (1) =>
          [for Column in 1 .. L'Last (1) => (if Column <= Row then Real (L (Row, Column)) else To_Real (0))]])
   with
     Pre  => Is_Square (L),
     Post =>
       Has_Size (Lower_Triangle'Result, L'Last (1), L'Last (1))
       and then (for all Row in 1 .. L'Last (1) =>
                   (for all Column in 1 .. L'Last (1) =>
                      Lower_Triangle'Result (Row, Column)
                      = (if Column <= Row then Real (L (Row, Column)) else To_Real (0))));

   --  The terms after Column are zero, because L (Column, Count) is above the diagonal.
   procedure Lemma_Row_Product (L : Matrix; Row, Column : Positive; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Is_Square (L) and then Row <= L'Last (1) and then Column <= Row and then Count <= L'Last (1),
     Post               =>
       Row_Dot (Lower_Triangle (L), Column, Row_Of (Lower_Triangle (L), Row), Count)
       = Merit.Exact.Row_Product (L, Row, Column, Integer'Min (Count, Column)),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Row_Product (L : Matrix; Row, Column : Positive; Count : Natural) is
   begin
      if Count > 0 then
         Lemma_Row_Product (L, Row, Column, Count - 1);
      end if;
   end Lemma_Row_Product;

   --  L L' is symmetric.
   procedure Lemma_Square_Order (L : Real_Matrix; Row, Column : Positive; Count : Natural)
   with
     Global             => null,
     Pre                =>
       Is_Based (L) and then Row <= L'Last (1) and then Column <= L'Last (1) and then Count <= L'Last (2),
     Post               =>
       Row_Dot (L, Column, Row_Of (L, Row), Count) = Row_Dot (L, Row, Row_Of (L, Column), Count),
     Subprogram_Variant => (Decreases => Count);

   procedure Lemma_Square_Order (L : Real_Matrix; Row, Column : Positive; Count : Natural) is
   begin
      if Count > 0 then
         Lemma_Square_Order (L, Row, Column, Count - 1);
      end if;
   end Lemma_Square_Order;

   --  The deviation of Merit.Exact is that of theorem 3, also above the diagonal.
   procedure Lemma_Deviation (Given : Problem; L : Matrix; Shift : Factor; Row, Column : Positive)
   with
     Global => null,
     Pre    =>
       Is_Square (L)
       and then L'Last (1) = Given.Input_Count
       and then Row <= Given.Input_Count
       and then Column <= Given.Input_Count,
     Post   =>
       Deviation (Input_Hessian (Given), Lower_Triangle (L), Real (Shift), Row, Column)
       = Merit.Exact.Deviation (Given.Hessian, L, Shift, Integer'Max (Row, Column), Integer'Min (Row, Column));

   procedure Lemma_Deviation (Given : Problem; L : Matrix; Shift : Factor; Row, Column : Positive) is
      Lower : constant Real_Matrix := Lower_Triangle (L);
   begin
      if Column <= Row then
         Lemma_Row_Product (L, Row, Column, L'Last (1));
      else
         Lemma_Square_Order (Lower, Row, Column, L'Last (1));
         Lemma_Row_Product (L, Column, Row, L'Last (1));
      end if;
   end Lemma_Deviation;

   --  The lemma sees only real numbers.
   procedure Lemma_Divide (Count, Value, Bound : Valid_Big_Real)
   with Global => null, Pre => Count > To_Real (0) and then Count * Value <= Count * Bound, Post => Value <= Bound;

   procedure Lemma_Divide (Count, Value, Bound : Valid_Big_Real) is null;

   --  Bound is (Shift - Curvature) / n. The next lemmas show that it bounds one entry, one row, and the matrix.
   procedure Lemma_Entry_Within
     (Given : Problem; L : Matrix; Shift : Factor; Curvature, Bound : Valid_Big_Real; Row, Column : Positive)
   with
     Global => null,
     Pre    =>
       Is_Square (L)
       and then L'Last (1) = Given.Input_Count
       and then Row <= Given.Input_Count
       and then Column <= Given.Input_Count
       and then Merit.Exact.Shows_Curvature (Given, L, Shift, Curvature)
       and then To_Real (Given.Input_Count) * Bound = Real (Shift) - Curvature,
     Post   => abs Deviation (Input_Hessian (Given), Lower_Triangle (L), Real (Shift), Row, Column) <= Bound;

   procedure Lemma_Entry_Within
     (Given : Problem; L : Matrix; Shift : Factor; Curvature, Bound : Valid_Big_Real; Row, Column : Positive)
   is
      Larger          : constant Positive := Integer'Max (Row, Column);
      Smaller         : constant Positive := Integer'Min (Row, Column);
      Exact_Deviation : constant Valid_Big_Real :=
        Merit.Exact.Deviation (Given.Hessian, L, Shift, Larger, Smaller);
   begin
      pragma Assert (To_Real (Given.Input_Count) * abs Exact_Deviation <= Real (Shift) - Curvature);
      Lemma_Divide (To_Real (Given.Input_Count), abs Exact_Deviation, Bound);
      Lemma_Deviation (Given, L, Shift, Row, Column);
   end Lemma_Entry_Within;

   procedure Lemma_Row_Within
     (Given : Problem; L : Matrix; Shift : Factor; Curvature, Bound : Valid_Big_Real; Row : Positive)
   with
     Global => null,
     Pre    =>
       Is_Square (L)
       and then L'Last (1) = Given.Input_Count
       and then Row <= Given.Input_Count
       and then Merit.Exact.Shows_Curvature (Given, L, Shift, Curvature)
       and then To_Real (Given.Input_Count) * Bound = Real (Shift) - Curvature,
     Post   =>
       (for all Column in 1 .. Given.Input_Count =>
          abs Deviation (Input_Hessian (Given), Lower_Triangle (L), Real (Shift), Row, Column) <= Bound);

   procedure Lemma_Row_Within
     (Given : Problem; L : Matrix; Shift : Factor; Curvature, Bound : Valid_Big_Real; Row : Positive) is
   begin
      for Column in 1 .. Given.Input_Count loop
         Lemma_Entry_Within (Given, L, Shift, Curvature, Bound, Row, Column);
         pragma
           Loop_Invariant
             (for all Done in 1 .. Column =>
                abs Deviation (Input_Hessian (Given), Lower_Triangle (L), Real (Shift), Row, Done) <= Bound);
      end loop;
   end Lemma_Row_Within;

   procedure Lemma_Deviates_Within
     (Given : Problem; L : Matrix; Shift : Factor; Curvature, Bound : Valid_Big_Real)
   with
     Global => null,
     Pre    =>
       Is_Square (L)
       and then L'Last (1) = Given.Input_Count
       and then Merit.Exact.Shows_Curvature (Given, L, Shift, Curvature)
       and then To_Real (Given.Input_Count) * Bound = Real (Shift) - Curvature,
     Post   => Deviates_Within (Input_Hessian (Given), Lower_Triangle (L), Real (Shift), Bound);

   procedure Lemma_Deviates_Within
     (Given : Problem; L : Matrix; Shift : Factor; Curvature, Bound : Valid_Big_Real) is
   begin
      for Row in 1 .. Given.Input_Count loop
         Lemma_Row_Within (Given, L, Shift, Curvature, Bound, Row);
         pragma
           Loop_Invariant
             (for all Done in 1 .. Row =>
                (for all Column in 1 .. Given.Input_Count =>
                   abs Deviation (Input_Hessian (Given), Lower_Triangle (L), Real (Shift), Done, Column) <= Bound));
      end loop;
   end Lemma_Deviates_Within;

   procedure Lemma_Input_Curvature
     (Given : Problem; L : Matrix; Shift : Factor; Curvature : Valid_Big_Real; Inputs : Real_Vector)
   with
     Global => null,
     Pre    =>
       Is_Square (L)
       and then L'Last (1) = Given.Input_Count
       and then Merit.Exact.Shows_Curvature (Given, L, Shift, Curvature)
       and then Has_Size (Inputs, Given.Input_Count),
     Post   => Curvature * Dot (Inputs, Inputs) <= Curvature_Along (Input_Hessian (Given), Inputs);

   procedure Lemma_Input_Curvature
     (Given : Problem; L : Matrix; Shift : Factor; Curvature : Valid_Big_Real; Inputs : Real_Vector)
   is
      Count : constant Merit.Problems.Size := Given.Input_Count;
   begin
      if Count > 0 then
         declare
            Bound : constant Valid_Big_Real := (Real (Shift) - Curvature) / To_Real (Count);
         begin
            pragma Assert (To_Real (Count) * Bound = Real (Shift) - Curvature);
            Lemma_Deviates_Within (Given, L, Shift, Curvature, Bound);
            Theorem_3 (Input_Hessian (Given), Lower_Triangle (L), Real (Shift), Bound, Inputs);
         end;
      end if;
   end Lemma_Input_Curvature;

   procedure Lemma_Has_Block (Given : Problem)
   with Global => null, Post => Has_Block (Hessian (Given), Input_Hessian (Given), Real (Given.Slack_Weight));

   procedure Lemma_Has_Block (Given : Problem) is null;

   procedure Lemma_Curvature
     (Given : Problem; L : Matrix; Shift : Factor; Curvature : Valid_Big_Real; V : Real_Vector) is
   begin
      Lemma_Input_Curvature (Given, L, Shift, Curvature, V (1 .. Given.Input_Count));
      Lemma_Has_Block (Given);
      Lemma_Block_Curvature (Hessian (Given), Input_Hessian (Given), Real (Given.Slack_Weight), Curvature, V);
   end Lemma_Curvature;

end Theory.Curvature_Connection;

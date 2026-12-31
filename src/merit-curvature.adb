with SPARK.Big_Reals;    use SPARK.Big_Reals;
with Merit.Factor_Facts; use Merit.Factor_Facts;

package body Merit.Curvature with SPARK_Mode is

   --  Scalar product of two rows
   --
   --  This product has one margin for all terms, because an enclosure for each term costs approximately five times
   --  as much. The margin comes from the norms of the two rows: |a b| <= (a² + b²) / 2 for each term, so all terms
   --  and all partial sums are at most Scale.

   Largest_Scale : constant := 2.0 ** 279;
   subtype Scale_Type is Long_Float range 1.0 .. Largest_Scale;
   subtype Partial_Sum is Long_Float range -2.0 ** 282 .. 2.0 ** 282;

   --  At least the rounding errors of one term, relative to Scale.
   Relative_Error : constant := 2.0 ** (-49);

   function Error_Limit (Count : Natural; Scale : Scale_Type) return Big_Real
   is (To_Real (Count) * (Real (Scale) * Real (Relative_Error)))
   with Ghost;

   procedure Lemma_Product_Error (Left, Right : Factor; Scale : Scale_Type)
   with
     Ghost,
     Global => null,
     Pre    => abs (Real (Left) * Real (Right)) <= Real (Scale),
     Post   =>
       abs (Real (Left * Right) - Real (Left) * Real (Right))
       <= Real (Scale) * Real (2.0 ** (-52)) + Real (2.0 ** (-1000));

   procedure Lemma_Product_Error (Left, Right : Factor; Scale : Scale_Type) is null;

   procedure Lemma_Sum_Error (Left, Right : Partial_Sum; Scale : Scale_Type)
   with
     Ghost,
     Global => null,
     Pre    => abs (Real (Left) + Real (Right)) <= Real (4.0) * Real (Scale),
     Post   =>
       abs (Real (Left + Right) - (Real (Left) + Real (Right)))
       <= Real (Scale) * Real (2.0 ** (-50)) + Real (2.0 ** (-1000));

   procedure Lemma_Sum_Error (Left, Right : Partial_Sum; Scale : Scale_Type) is null;

   procedure Lemma_Mean_Of_Squares (Left, Right : Big_Real)
   with
     Ghost,
     Global => null,
     Post   => To_Real (2) * abs (Left * Right) <= Left * Left + Right * Right;

   procedure Lemma_Mean_Of_Squares (Left, Right : Big_Real) is
   begin
      pragma Assert ((Left - Right) * (Left - Right) >= To_Real (0));
      pragma Assert ((Left + Right) * (Left + Right) >= To_Real (0));
   end Lemma_Mean_Of_Squares;

   --  Count errors are small in relation to Scale.
   procedure Lemma_Error_Limit (Count : Natural; Scale : Scale_Type)
   with
     Ghost,
     Global => null,
     Pre    => Count < Largest_Size,
     Post   =>
       Error_Limit (Count + 1, Scale) = Error_Limit (Count, Scale) + Real (Scale) * Real (Relative_Error)
       and then Error_Limit (Count, Scale) >= To_Real (0)
       and then Error_Limit (Count + 1, Scale) <= Real (Scale);

   procedure Lemma_Error_Limit (Count : Natural; Scale : Scale_Type) is null;

   --  One step of the sum in Row_Product
   procedure Lemma_Term
     (Sum : Partial_Sum; Left, Right : Factor; Before : Big_Real; Count : Natural; Scale : Scale_Type)
   with
     Ghost,
     Global => null,
     Pre    =>
       Count < Largest_Size
       and then abs (Real (Left) * Real (Right)) <= Real (Scale)
       and then abs Before <= Real (Scale)
       and then abs (Before + Real (Left) * Real (Right)) <= Real (Scale)
       and then abs (Real (Sum) - Before) <= Error_Limit (Count, Scale),
     Post   =>
       abs (Real (Sum + Left * Right) - (Before + Real (Left) * Real (Right))) <= Error_Limit (Count + 1, Scale)
       and then Sum + Left * Right in Partial_Sum;

   procedure Lemma_Term
     (Sum : Partial_Sum; Left, Right : Factor; Before : Big_Real; Count : Natural; Scale : Scale_Type)
   is
   begin
      Lemma_Error_Limit (Count, Scale);
      pragma Assert (abs Real (Sum) <= abs Before + Real (Scale));
      Lemma_Product_Error (Left, Right, Scale);
      Lemma_Sum_Error (Sum, Left * Right, Scale);
      pragma Assert (Real (2.0 ** (-1000)) <= Real (Scale) * Real (2.0 ** (-53)));
      pragma Assert (abs Real (Sum + Left * Right) <= Real (2.0) * Real (Scale));
   end Lemma_Term;

   procedure Lemma_Float_Of_Size (Count : Size)
   with Ghost, Global => null, Post => Real (Long_Float (Count)) = To_Real (Count);

   procedure Lemma_Float_Of_Size (Count : Size) is null;

   subtype Margin_Per_Term is Long_Float range 2.0 ** (-46) .. 2.0 ** 233;

   function Margin (Count : Size; Scale : Scale_Type) return Long_Float
   with
     Global => null,
     Post   => Margin'Result in 0.0 .. 2.0 ** 250 and then Real (Margin'Result) >= Error_Limit (Count, Scale);

   procedure Lemma_Margin_Rounding (Count : Long_Float; Per_Term : Margin_Per_Term)
   with
     Ghost,
     Global => null,
     Pre    => Count in 1.0 .. 65_536.0,
     Post   =>
       Count * Per_Term in 0.0 .. 2.0 ** 250
       and then Real (2.0) * Real (Count * Per_Term) >= Real (Count) * Real (Per_Term);

   procedure Lemma_Margin_Rounding (Count : Long_Float; Per_Term : Margin_Per_Term) is null;

   function Margin (Count : Size; Scale : Scale_Type) return Long_Float is
      Per_Term : constant Margin_Per_Term := Scale * (2.0 ** (-46));
   begin
      if Count = 0 then
         return 0.0;
      end if;
      Lemma_Float_Of_Size (Count);
      Lemma_Margin_Rounding (Long_Float (Count), Per_Term);
      pragma Assert (Real (Per_Term) >= Real (2.0) * (Real (Scale) * Real (Relative_Error)));
      Lemma_Order (To_Real (Count), Real (2.0) * (Real (Scale) * Real (Relative_Error)), Real (Per_Term));
      return Long_Float (Count) * Per_Term;
   end Margin;

   function Row_Product (L : Matrix; Left, Right : Positive; Count : Natural; Scale : Scale_Type) return Enclosure
   with
     Global => null,
     Pre    =>
       Is_Square (L)
       and then Left <= L'Last (1)
       and then Right <= L'Last (1)
       and then Count <= L'Last (2)
       and then Exact.Row_Product (L, Left, Left, Count) <= Real (Scale)
       and then Exact.Row_Product (L, Right, Right, Count) <= Real (Scale),
     Post   =>
       Contains (Row_Product'Result, Exact.Row_Product (L, Left, Right, Count))
       and then Is_Within (Row_Product'Result, Real (2.0 ** 290));

   function Row_Product (L : Matrix; Left, Right : Positive; Count : Natural; Scale : Scale_Type) return Enclosure is
      Sum : Partial_Sum := 0.0;
   begin
      for Column in 1 .. Count loop
         Lemma_Partial_Norm (L, Left, Column, Count);
         Lemma_Partial_Norm (L, Right, Column, Count);
         Lemma_Partial_Norm (L, Left, Column - 1, Column);
         Lemma_Partial_Norm (L, Right, Column - 1, Column);
         Lemma_Mean_Of_Squares (Real (L (Left, Column)), Real (L (Right, Column)));
         Lemma_Term
           (Sum,
            L (Left, Column),
            L (Right, Column),
            Exact.Row_Product (L, Left, Right, Column - 1),
            Column - 1,
            Scale);
         Sum := Sum + L (Left, Column) * L (Right, Column);
         pragma Loop_Invariant
           (abs (Real (Sum) - Exact.Row_Product (L, Left, Right, Column)) <= Error_Limit (Column, Scale));
         pragma Loop_Invariant
           (To_Real (2) * abs Exact.Row_Product (L, Left, Right, Column)
            <= Exact.Row_Product (L, Left, Left, Column) + Exact.Row_Product (L, Right, Right, Column));
      end loop;
      return Enclosure'(Sum, Sum) + (Low => -Margin (Count, Scale), High => Margin (Count, Scale));
   end Row_Product;

   --  Pivots

   --  The range of the remainder of an entry
   subtype Remainder_Value is Long_Float range -2.0 ** 295 .. 2.0 ** 295;

   function Clamped (Value : Long_Float) return Factor
   is (if Value > Largest_Factor then Largest_Factor elsif Value < -Largest_Factor then -Largest_Factor else Value);

   --  Approximately the square root. The accuracy is not proven.
   function Square_Root (Value : Remainder_Value) return Factor
   with Global => null, Pre => Value > 0.0, Post => Square_Root'Result >= 0.0;

   function Square_Root (Value : Remainder_Value) return Factor is
      subtype Reduced is Long_Float range 0.0 .. Largest_Bound;
      Mantissa : Reduced := Value;
      Power    : Long_Float range 0.0 .. 2.0 ** 200 := 1.0;
      Root     : Long_Float range 0.5 .. 8.0 := 1.5;
   begin
      --  Reduce the value to the range 1 .. 4. The limit of the loops is sufficient for each pivot of practical size.
      for Step in 1 .. 100 loop
         pragma Loop_Invariant (Power in 1.0 .. 2.0 ** 100);
         exit when Mantissa < 4.0 or else Power >= 2.0 ** 99;
         Mantissa := Mantissa * 0.25;
         Power := Power * 2.0;
      end loop;
      for Step in 1 .. 100 loop
         pragma Loop_Invariant (Power in 0.0 .. 2.0 ** 100);
         exit when Mantissa >= 1.0;
         Mantissa := Mantissa * 4.0;
         Power := Power * 0.5;
      end loop;
      if Mantissa not in 1.0 .. 4.0 then
         return 0.0;
      end if;
      --  Newton's method
      for Step in 1 .. 6 loop
         pragma Loop_Invariant (Root in 0.5 .. 8.0);
         Root := 0.5 * (Root + Mantissa / Root);
      end loop;
      return Long_Float'Max (0.0, Clamped (Root * Power));
   end Square_Root;

   --  Factorization

   --  Calculates L (Row, Column) from the entries before it, and includes its deviation in Largest. Norm encloses the
   --  sum of the squares of the entries of the row so far.
   procedure Append_Entry
     (Given          : Problem;
      Claim          : Factor;
      Row, Column    : Positive;
      L              : in out Matrix;
      Row_Norms      : Enclosure_Vector;
      Norm           : in out Enclosure;
      Inverse_Pivots : in out Vector;
      Largest        : in out Bound)
   with
     Global => null,
     Pre    =>
       Is_Square (L)
       and then L'Last (1) = Given.Input_Count
       and then Row <= Given.Input_Count
       and then Column <= Row
       and then Row_Norms'First = 1
       and then Row_Norms'Last = Given.Input_Count
       and then Inverse_Pivots'First = 1
       and then Inverse_Pivots'Last = Given.Input_Count
       and then Largest >= 0.0
       and then Contains (Norm, Exact.Row_Product (L, Row, Row, Column - 1))
       and then Is_Within (Norm, Steps (Column - 1))
       and then Holds_Norms (L, Row_Norms, Row - 1)
       and then Row_Deviates_Within (Given.Hessian, L, Claim, Row, Column - 1, Largest),
     Post   =>
       Real (Largest) >= Real (Largest'Old)
       and then Contains (Norm, Exact.Row_Product (L, Row, Row, Column))
       and then Is_Within (Norm, Steps (Column))
       and then Holds_Norms (L, Row_Norms, Row - 1)
       and then Row_Deviates_Within (Given.Hessian, L, Claim, Row, Column, Largest)
       and then Changes_Only_Row (L'Old, L, Row);

   procedure Append_Entry
     (Given          : Problem;
      Claim          : Factor;
      Row, Column    : Positive;
      L              : in out Matrix;
      Row_Norms      : Enclosure_Vector;
      Norm           : in out Enclosure;
      Inverse_Pivots : in out Vector;
      Largest        : in out Bound)
   is
      Before         : constant Matrix := L
      with Ghost;
      Largest_Before : constant Bound := Largest
      with Ghost;

      Scale     : Scale_Type;
      Partial   : Enclosure;
      Remainder : Enclosure;
      Middle    : Remainder_Value;
      Value     : Factor;
   begin
      pragma Assert (Steps (Column) <= Real (Largest_Scale));
      Scale := (if Norm.High > 1.0 then Norm.High else 1.0);
      pragma Assert (Exact.Row_Product (L, Row, Row, Column - 1) <= Real (Scale));
      if Column < Row then
         Lemma_Norm (L, Row_Norms, Row - 1, Column);
         Lemma_Partial_Norm (L, Column, Column - 1, Column);
         if Row_Norms (Column).High > Scale then
            Scale := Row_Norms (Column).High;
         end if;
         pragma Assert (Exact.Row_Product (L, Column, Column, Column - 1) <= Real (Scale));
      end if;
      Partial := Row_Product (L, Row, Column, Column - 1, Scale);

      --  The entry of H - Claim * I minus the products of the earlier columns
      Remainder := Enclosure'(-Partial.High, -Partial.Low) + Exactly (Given.Hessian (Row, Column));
      pragma Assert
        (Contains
           (Remainder,
            Real (Given.Hessian (Row, Column)) - Exact.Row_Product (Before, Row, Column, Column - 1)));
      if Row = Column then
         pragma Assert (Real (-Claim) = -Real (Claim));
         Remainder := Remainder + Exactly (-Claim);
      end if;
      pragma Assert
        (Contains
           (Remainder,
            Real (Given.Hessian (Row, Column))
            - (if Row = Column then Real (Claim) else To_Real (0))
            - Exact.Row_Product (Before, Row, Column, Column - 1)));

      pragma Assert (Remainder.Low >= -2.0 ** 292 and then Remainder.High <= 2.0 ** 292);
      Middle := 0.5 * Remainder.Low + 0.5 * Remainder.High;
      if Column < Row then
         Value := Clamped (Middle * Inverse_Pivots (Column));
      else
         Value := (if Middle > 0.0 then Square_Root (Middle) else 0.0);
         Inverse_Pivots (Row) := (if Value > 2.0 ** (-90) then 1.0 / Value else 0.0);
      end if;
      L (Row, Column) := Value;
      pragma Assert (Changes_Only_Entry (Before, L, Row, Column));
      Lemma_Changed_Entry (Before, L, Row, Column);
      Lemma_Norms_After_Change (Before, L, Row_Norms, Row);
      Lemma_Product_Before_Entry (Before, L, Row, Column, Column);
      Lemma_Product_Before_Entry (Before, L, Row, Column, Row);

      pragma Assert
        (Exact.Row_Product (L, Row, Column, Column)
         = Exact.Row_Product (Before, Row, Column, Column - 1) + Real (Value) * Real (L (Column, Column)));
      pragma Assert
        (Exact.Row_Product (L, Row, Row, Column)
         = Exact.Row_Product (Before, Row, Row, Column - 1) + Real (Value) * Real (Value));

      pragma Assert (Real (-Value) * Real (L (Column, Column)) = -(Real (Value) * Real (L (Column, Column))));
      Remainder := Remainder + Product (-Value, L (Column, Column));
      pragma Assert (Contains (Remainder, Exact.Deviation (Given.Hessian, L, Claim, Row, Column)));
      if Magnitude (Remainder) > Largest then
         Largest := Magnitude (Remainder);
      end if;
      pragma Assert (abs Exact.Deviation (Given.Hessian, L, Claim, Row, Column) <= Real (Largest));
      Lemma_Next_Entry (Given.Hessian, Before, L, Claim, Row, Column, Largest_Before, Largest);
      Norm := Norm + Product (Value, Value);
   end Append_Entry;

   --  Calculates one row of L, its norm and its pivot.
   procedure Append_Row
     (Given          : Problem;
      Claim          : Factor;
      Row            : Positive;
      L              : in out Matrix;
      Row_Norms      : in out Enclosure_Vector;
      Inverse_Pivots : in out Vector;
      Largest        : in out Bound)
   with
     Global => null,
     Pre    =>
       Is_Square (L)
       and then L'Last (1) = Given.Input_Count
       and then Row <= Given.Input_Count
       and then Row_Norms'First = 1
       and then Row_Norms'Last = Given.Input_Count
       and then Inverse_Pivots'First = 1
       and then Inverse_Pivots'Last = Given.Input_Count
       and then Largest >= 0.0
       and then Holds_Norms (L, Row_Norms, Row - 1)
       and then Deviates_Within (Given.Hessian, L, Claim, Row - 1, Largest),
     Post   =>
       Largest >= 0.0
       and then Holds_Norms (L, Row_Norms, Row)
       and then Deviates_Within (Given.Hessian, L, Claim, Row, Largest);

   procedure Append_Row
     (Given          : Problem;
      Claim          : Factor;
      Row            : Positive;
      L              : in out Matrix;
      Row_Norms      : in out Enclosure_Vector;
      Inverse_Pivots : in out Vector;
      Largest        : in out Bound)
   is
      Before         : constant Matrix := L
      with Ghost;
      Largest_Before : constant Bound := Largest
      with Ghost;

      Norms_Before   : constant Enclosure_Vector := Row_Norms
      with Ghost;

      Norm : Enclosure := Zero;
   begin
      Lemma_No_Change (L, Row);
      Lemma_No_Row_Deviations (Given.Hessian, L, Claim, Row, Largest);
      for Column in 1 .. Row loop
         pragma Loop_Invariant (Real (Largest) >= Real (Largest'Loop_Entry));
         pragma Loop_Invariant (Contains (Norm, Exact.Row_Product (L, Row, Row, Column - 1)));
         pragma Loop_Invariant (Is_Within (Norm, Steps (Column - 1)));
         pragma Loop_Invariant (Holds_Norms (L, Row_Norms, Row - 1));
         pragma Loop_Invariant (Row_Deviates_Within (Given.Hessian, L, Claim, Row, Column - 1, Largest));
         pragma Loop_Invariant (Changes_Only_Row (Before, L, Row));
         declare
            Previous : constant Matrix := L
            with Ghost;
         begin
            Append_Entry (Given, Claim, Row, Column, L, Row_Norms, Norm, Inverse_Pivots, Largest);
            Lemma_Changes_In_Row (Before, Previous, L, Row);
         end;
      end loop;
      Row_Norms (Row) := Norm;
      Lemma_Next_Norm (L, Norms_Before, Row_Norms, Row);
      Lemma_Next_Row (Given.Hessian, Before, L, Claim, Row, Largest_Before, Largest);
   end Append_Row;

   procedure Measure_Curvature
     (Given          : Problem;
      Claim          : Factor;
      L              : out Matrix;
      Row_Norms      : out Enclosure_Vector;
      Inverse_Pivots : out Vector;
      Curvature      : out Bound;
      Fits           : out Boolean)
   is
      Largest : Bound := 0.0;
      Loss    : Enclosure;
      Lowered : Enclosure;
   begin
      Clear (L);
      Clear (Row_Norms);
      Clear (Inverse_Pivots);
      Lemma_No_Norms (L, Row_Norms);
      Lemma_No_Deviations (Given.Hessian, L, Claim, Largest);
      for Row in 1 .. Given.Input_Count loop
         Append_Row (Given, Claim, Row, L, Row_Norms, Inverse_Pivots, Largest);
         pragma Loop_Invariant (Largest >= 0.0);
         pragma Loop_Invariant (Holds_Norms (L, Row_Norms, Row));
         pragma Loop_Invariant (Deviates_Within (Given.Hessian, L, Claim, Row, Largest));
      end loop;

      Fits := Largest <= Largest_Factor;
      if not Fits then
         Curvature := 0.0;
         return;
      end if;
      --  No absolute row sum of the deviations is more than Input_Count * Largest.
      Loss := Product (Long_Float (Given.Input_Count), Largest);
      Lemma_Float_Of_Size (Given.Input_Count);
      Lowered := Exactly (Claim) + (Low => -Loss.High, High => -Loss.Low);
      pragma Assert
        (Real (Lowered.Low) <= Real (Claim) - To_Real (Given.Input_Count) * Real (Largest));
      Curvature := (if Lowered.Low < Given.Slack_Weight then Lowered.Low else Given.Slack_Weight);
      pragma Assert (Real (Curvature) <= Real (Lowered.Low));
      Lemma_Order (To_Real (Given.Input_Count), To_Real (0), Real (Largest));
      Lemma_Shows_Curvature (Given, L, Claim, Largest, Curvature);
   end Measure_Curvature;

end Merit.Curvature;

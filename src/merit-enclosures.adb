package body Merit.Enclosures with SPARK_Mode is

   --  Widening moves a bound by at most this value.
   Largest_Widening : constant := 2.0 ** 256;

   --  The range of a rounded result before the widening.
   subtype Rounded is Long_Float range -2.0 ** 301 .. 2.0 ** 301;

   --  More than the rounding error of an operation with the result Value. The second term covers subnormal results.
   function Margin (Value : Rounded) return Long_Float
   is (abs Value * 2.0 ** (-52) + 2.0 ** (-1000));

   function Below (Value : Rounded) return Long_Float
   is (Value - Margin (Value))
   with Post => Below'Result < Value and then Real (Below'Result) >= Real (Value) - Real (Largest_Widening);

   function Above (Value : Rounded) return Long_Float
   is (Value + Margin (Value))
   with Post => Above'Result > Value and then Real (Above'Result) <= Real (Value) + Real (Largest_Widening);

   procedure Clear (Items : out Vector) is
   begin
      for Index in Items'Range loop
         Items (Index) := 0.0;
         pragma Loop_Invariant
           (for all Other in Items'First .. Index => Items (Other)'Initialized and then Items (Other) = 0.0);
      end loop;
   end Clear;

   procedure Clear (Items : out Matrix) is
   begin
      for Row in Items'Range (1) loop
         for Column in Items'Range (2) loop
            Items (Row, Column) := 0.0;
            pragma Loop_Invariant
              (for all Other in Items'First (2) .. Column =>
                 Items (Row, Other)'Initialized and then Items (Row, Other) = 0.0);
            pragma Loop_Invariant
              (for all Other in Items'First (1) .. Row - 1 =>
                 (for all Index in Items'Range (2) =>
                    Items (Other, Index)'Initialized and then Items (Other, Index) = 0.0));
         end loop;
         pragma Loop_Invariant
           (for all Other in Items'First (1) .. Row =>
              (for all Index in Items'Range (2) =>
                    Items (Other, Index)'Initialized and then Items (Other, Index) = 0.0));
      end loop;
   end Clear;

   procedure Clear (Items : out Enclosure_Vector) is
   begin
      for Index in Items'Range loop
         Items (Index) := Zero;
         pragma Loop_Invariant
           (for all Other in Items'First .. Index => Items (Other)'Initialized and then Items (Other) = Zero);
      end loop;
   end Clear;

   procedure Clear (Items : out Small_Enclosure_Vector) is
   begin
      for Index in Items'Range loop
         Items (Index) := Zero;
         pragma Loop_Invariant
           (for all Other in Items'First .. Index => Items (Other)'Initialized and then Items (Other) = Zero);
      end loop;
   end Clear;

   --  Rounding keeps the order, so a number below the rounded result is not above the exact result. The provers need
   --  the term "+ 0.0": it is the rounded value of Limit.

   procedure Lemma_Sum_Order (Left, Right, Limit : Rounded)
   with
     Ghost,
     Global => null,
     Post   =>
       (if Real (Left) + Real (Right) <= Real (Limit) then Left + Right <= Limit + 0.0)
       and then (if Real (Left) + Real (Right) >= Real (Limit) then Left + Right >= Limit + 0.0);

   procedure Lemma_Sum_Order (Left, Right, Limit : Rounded) is null;

   procedure Lemma_Product_Order (Left, Right : Factor; Limit : Rounded)
   with
     Ghost,
     Global => null,
     Post   =>
       (if Real (Left) * Real (Right) <= Real (Limit) then Left * Right <= Limit + 0.0)
       and then (if Real (Left) * Real (Right) >= Real (Limit) then Left * Right >= Limit + 0.0);

   procedure Lemma_Product_Order (Left, Right : Factor; Limit : Rounded) is null;

   function Product (Left, Right : Factor) return Enclosure is
      Nearest : constant Rounded := Left * Right;
      Low     : constant Long_Float := Below (Nearest);
      High    : constant Long_Float := Above (Nearest);
   begin
      Lemma_Product_Order (Left, Right, Low);
      Lemma_Product_Order (Left, Right, High);
      pragma Assert (Low >= -Largest_Term);
      pragma Assert (High <= Largest_Term);
      return (Low, High);
   end Product;

   function Product (Left : Factor; Right : Small_Enclosure) return Enclosure is
      Of_Low  : constant Rounded := Left * Right.Low;
      Of_High : constant Rounded := Left * Right.High;
      Low     : constant Long_Float := Below (Long_Float'Min (Of_Low, Of_High));
      High    : constant Long_Float := Above (Long_Float'Max (Of_Low, Of_High));
   begin
      Lemma_Product_Order (Left, Right.Low, Low);
      Lemma_Product_Order (Left, Right.High, Low);
      Lemma_Product_Order (Left, Right.Low, High);
      Lemma_Product_Order (Left, Right.High, High);
      pragma Assert (Low >= -Largest_Term);
      pragma Assert (High <= Largest_Term);
      return (Low, High);
   end Product;

   procedure Lemma_Product_Contains (Left : Factor; Right : Small_Enclosure; Exact : Big_Real) is
   begin
      if Left >= 0.0 then
         pragma Assert (Real (Left) * Real (Right.Low) <= Real (Left) * Exact);
         pragma Assert (Real (Left) * Exact <= Real (Left) * Real (Right.High));
      else
         pragma Assert (Real (Left) * Real (Right.Low) >= Real (Left) * Exact);
         pragma Assert (Real (Left) * Exact >= Real (Left) * Real (Right.High));
      end if;
   end Lemma_Product_Contains;

   function "+" (Total, Term : Enclosure) return Enclosure is
      Nearest_Low  : constant Rounded := Total.Low + Term.Low;
      Nearest_High : constant Rounded := Total.High + Term.High;
      Low          : constant Long_Float := Below (Nearest_Low);
      High         : constant Long_Float := Above (Nearest_High);
   begin
      Lemma_Sum_Order (Total.Low, Term.Low, Low);
      Lemma_Sum_Order (Total.High, Term.High, High);
      pragma Assert (Real (Low) >= Real (Total.Low) - Real (Largest_Step));
      pragma Assert (Real (High) <= Real (Total.High) + Real (Largest_Step));
      pragma Assert (Real (Low) >= Real (Bound'First));
      pragma Assert (Real (High) <= Real (Bound'Last));
      return (Low, High);
   end "+";

   function Sum_Of_Products (Left, Right : Vector) return Enclosure is
      Total : Enclosure := Zero;
   begin
      for Offset in 0 .. Left'Length - 1 loop
         pragma Loop_Invariant (Contains (Total, Exact_Sum_Of_Products (Left, Right, Offset)));
         pragma Loop_Invariant (Is_Within (Total, To_Real (Offset) * Real (Largest_Step)));
         Total := Total + Product (Left (Left'First + Offset), Right (Right'First + Offset));
      end loop;
      return Total;
   end Sum_Of_Products;

end Merit.Enclosures;

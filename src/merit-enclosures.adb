package body Merit.Enclosures with SPARK_Mode is

   Largest_Product : constant := Largest_Factor * Largest_Factor;

   --  Widening moves a bound by at most Largest_Widening. Rounding and widening together move it by at most
   --  Largest_Growth.
   Largest_Widening : constant := 2.0 ** 256;
   Largest_Growth   : constant := 2.0 ** 260;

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

   function Product (Left, Right : Factor) return Enclosure
   with
     Global => null,
     Post   =>
       Contains (Product'Result, Real (Left) * Real (Right))
       and then Product'Result.Low >= -2.0 * Largest_Product
       and then Product'Result.High <= 2.0 * Largest_Product;

   function Product (Left, Right : Factor) return Enclosure is
      Nearest : constant Rounded := Left * Right;
      Low     : constant Long_Float := Below (Nearest);
      High    : constant Long_Float := Above (Nearest);
   begin
      Lemma_Product_Order (Left, Right, Low);
      Lemma_Product_Order (Left, Right, High);
      return (Low, High);
   end Product;

   function Sum (Left, Right : Enclosure) return Enclosure
   with
     Global => null,
     Pre    =>
       Real (Left.Low) + Real (Right.Low) >= -Real (Largest_Bound) + Real (Largest_Growth)
       and then Real (Left.High) + Real (Right.High) <= Real (Largest_Bound) - Real (Largest_Growth),
     Post   =>
       Real (Sum'Result.Low) <= Real (Left.Low) + Real (Right.Low)
       and then Real (Sum'Result.High) >= Real (Left.High) + Real (Right.High)
       and then Real (Sum'Result.Low) >= Real (Left.Low) + Real (Right.Low) - Real (Largest_Growth)
       and then Real (Sum'Result.High) <= Real (Left.High) + Real (Right.High) + Real (Largest_Growth);

   function Sum (Left, Right : Enclosure) return Enclosure is
      Nearest_Low  : constant Rounded := Left.Low + Right.Low;
      Nearest_High : constant Rounded := Left.High + Right.High;
      Low          : constant Long_Float := Below (Nearest_Low);
      High         : constant Long_Float := Above (Nearest_High);
   begin
      Lemma_Sum_Order (Left.Low, Right.Low, Low);
      Lemma_Sum_Order (Left.High, Right.High, High);
      pragma Assert (Real (Low) >= Real (Bound'First));
      pragma Assert (Real (High) <= Real (Bound'Last));
      return (Low, High);
   end Sum;

   function Sum_Of_Products (Left, Right : Vector) return Enclosure is
      Total : Enclosure := Zero;
   begin
      for Offset in 0 .. Left'Length - 1 loop
         pragma Loop_Invariant (Contains (Total, Exact_Sum_Of_Products (Left, Right, Offset)));
         pragma Loop_Invariant (Real (Total.Low) >= -To_Real (Offset) * Real (2.0 * Largest_Growth));
         pragma Loop_Invariant (Real (Total.High) <= To_Real (Offset) * Real (2.0 * Largest_Growth));
         Total := Sum (Total, Product (Left (Left'First + Offset), Right (Right'First + Offset)));
      end loop;
      return Total;
   end Sum_Of_Products;

end Merit.Enclosures;

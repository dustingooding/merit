with Ada.Numerics.Big_Numbers.Big_Reals; use Ada.Numerics.Big_Numbers.Big_Reals;
with Ada.Numerics.Float_Random;          use Ada.Numerics.Float_Random;
with Checks;                             use Checks;
with Merit.Enclosures;                   use Merit.Enclosures;

--  Compares the enclosures with exact rational arithmetic.

procedure Test_Enclosures is

   package Conversions is new Float_Conversions (Long_Float);
   use Conversions;

   function Exact_Sum (Left, Right : Vector) return Valid_Big_Real is
      Sum : Valid_Big_Real := To_Real (0);
   begin
      for Offset in 0 .. Left'Length - 1 loop
         Sum := Sum + To_Big_Real (Left (Left'First + Offset)) * To_Big_Real (Right (Right'First + Offset));
      end loop;
      return Sum;
   end Exact_Sum;

   function Is_Inside (Item : Enclosure; Exact : Valid_Big_Real) return Boolean
   is (To_Big_Real (Item.Low) <= Exact and then Exact <= To_Big_Real (Item.High));

   function Width (Item : Enclosure) return Long_Float
   is (Item.High - Item.Low);

   function Sum_Of_Magnitudes (Left, Right : Vector) return Long_Float is
      Sum : Long_Float := 0.0;
   begin
      for Offset in 0 .. Left'Length - 1 loop
         Sum := Sum + abs (Left (Left'First + Offset) * Right (Right'First + Offset));
      end loop;
      return Sum;
   end Sum_Of_Magnitudes;

   procedure Test_Known_Sums is
      Empty     : constant Vector (1 .. 0) := [others => 0.0];
      Tenths    : constant Enclosure := Sum_Of_Products ([0.1], [0.1]);
      Cancelled : constant Vector := [2.0 ** 80, 1.0, -2.0 ** 80];
      Ones      : constant Vector := [1.0, 1.0, 1.0];
   begin
      Check (Sum_Of_Products (Empty, Empty) = Zero, "an empty sum is exactly zero");
      Check (Is_Inside (Tenths, Exact_Sum ([0.1], [0.1])), "the enclosure of 0.1 * 0.1 contains the exact product");
      Check (Tenths.Low < Tenths.High, "the enclosure of a rounded product has a width");
      Check
        (Is_Inside (Sum_Of_Products (Cancelled, Ones), To_Real (1)),
         "the enclosure contains a small sum of large terms that cancel");
   end Test_Known_Sums;

   procedure Test_Extreme_Values is
      Smallest : constant Long_Float := Long_Float'Succ (0.0);
      Tiny     : constant Vector := [Smallest, 0.5, -Smallest];
      Largest  : constant Vector (1 .. 1_000) := [others => Largest_Factor];
   begin
      Check
        (Is_Inside (Sum_Of_Products (Tiny, Tiny), Exact_Sum (Tiny, Tiny)),
         "the enclosure contains the products of subnormal numbers");
      Check
        (Is_Inside (Sum_Of_Products ([Smallest], [0.5]), Exact_Sum ([Smallest], [0.5])),
         "the enclosure contains a product that rounds to zero");
      Check
        (Is_Inside (Sum_Of_Products (Largest, Largest), Exact_Sum (Largest, Largest)),
         "the enclosure contains the sum of 1000 products of the largest factors");
   end Test_Extreme_Values;

   procedure Test_Different_Index_Ranges is
      Left  : constant Vector (5 .. 6) := [2.0, 3.0];
      Right : constant Vector (1 .. 2) := [10.0, 100.0];
   begin
      Check
        (Is_Inside (Sum_Of_Products (Left, Right), To_Real (320)),
         "vectors with different index ranges pair by position");
   end Test_Different_Index_Ranges;

   procedure Test_Random_Sums is
      Terms : constant := 60;

      --  The rounding of a sum of N terms is approximately N * 2.0 ** (-53) of the sum of the magnitudes. The factor 8
      --  is the permitted growth.
      Relative_Width : constant := 8.0 * 60.0 * 2.0 ** (-53);

      Source : Generator;

      function Random_Factor return Factor
      is ((2.0 * Long_Float (Random (Source)) - 1.0) * 10.0 ** Integer (6.0 * Random (Source) - 3.0));

      Left, Right : Vector (1 .. Terms);
   begin
      Reset (Source, Initiator => 1);
      for Round in 1 .. 1_000 loop
         for Index in Left'Range loop
            Left (Index) := Random_Factor;
            Right (Index) := Random_Factor;
         end loop;
         declare
            Result : constant Enclosure := Sum_Of_Products (Left, Right);
         begin
            Check (Is_Inside (Result, Exact_Sum (Left, Right)), "the enclosure contains random sum" & Round'Image);
            Check
              (Width (Result) <= Relative_Width * Sum_Of_Magnitudes (Left, Right),
               "the enclosure is narrow for random sum" & Round'Image);
         end;
      end loop;
   end Test_Random_Sums;

begin
   Test_Known_Sums;
   Test_Extreme_Values;
   Test_Different_Index_Ranges;
   Test_Random_Sums;
   Report;
end Test_Enclosures;

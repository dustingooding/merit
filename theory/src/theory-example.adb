with SPARK.Big_Reals;        use SPARK.Big_Reals;
with Theory.Algebra;         use Theory.Algebra;
with Theory.Curvature_Bound; use Theory.Curvature_Bound;
with Theory.Dense;           use Theory.Dense;
with Theory.Theorems;        use Theory.Theorems;

package body Theory.Example with SPARK_Mode is

   procedure Lemma_Preconditions_Can_Hold is
      Zero        : constant Valid_Big_Real := To_Real (0);
      One         : constant Valid_Big_Real := To_Real (1);
      Two         : constant Valid_Big_Real := To_Real (2);
      Upper       : constant Valid_Big_Real := To_Real (9) / To_Real (10);
      H           : constant Real_Matrix := [1 => [1 => Two]];
      G           : constant Real_Vector := [1 => To_Real (-4)];
      A           : constant Real_Matrix := [1 => [1 => One]];
      Limits      : constant Limit_Pairs :=
        [1 => (Has_Lower => False, Has_Upper => True, Lower => Zero, Upper => Upper)];
      X           : constant Real_Vector := [1 => One];
      Multipliers : constant Real_Vector := [1 => To_Real (21) / To_Real (10)];
      Y           : constant Real_Vector := [1 => Zero];
      Distance    : constant Valid_Big_Real := One / To_Real (20);
      R           : constant Real_Vector := Residual (H, G, A, X, Multipliers);
      Better      : Real_Vector (1 .. 1);
   begin
      pragma Assert (Row_Dot (H, 1, X, 1) = Two);
      pragma Assert (Column_Dot (A, 1, Multipliers, 1) = Multipliers (1));
      pragma Assert (R (1) = One / To_Real (10));
      pragma Assert (Row_Dot (A, 1, X, 1) = One);
      pragma Assert (Row_Dot (A, 1, Y, 1) = Zero);
      pragma Assert (Moved_Limits (A, Limits, X, Multipliers) (1).Upper = One);

      pragma Assert (Row_Dot (H, 1, Difference (Y, X), 1) = To_Real (-2));
      Theorem_1 (H, G, A, Limits, X, Multipliers, Y);

      pragma Assert (Dot (R, R, 1) = R (1) * R (1));
      pragma Assert (Row_Dot (H, 1, Difference (X, Y), 1) = Two);
      pragma Assert (Dot (Difference (X, Y), Difference (X, Y), 1) = One);
      Theorem_2 (H, G, A, Limits, X, Multipliers, Two, Distance, Y, Better);
      pragma Assert (Objective (H, G, Better) < Objective (H, G, Y));
   end Lemma_Preconditions_Can_Hold;

   procedure Lemma_Curvature_Can_Hold is
      Zero      : constant Valid_Big_Real := To_Real (0);
      One       : constant Valid_Big_Real := To_Real (1);
      Two       : constant Valid_Big_Real := To_Real (2);
      Shift     : constant Valid_Big_Real := To_Real (9) / To_Real (10);
      Bound     : constant Valid_Big_Real := One / To_Real (10);
      Curvature : constant Valid_Big_Real := To_Real (7) / To_Real (10);
      Block     : constant Real_Matrix := [[Two, One], [One, Two]];
      L         : constant Real_Matrix := [[One, Zero], [One, Zero]];
      H         : constant Real_Matrix := [[Two, One, Zero], [One, Two, Zero], [Zero, Zero, One]];
      V         : constant Real_Vector := [One, To_Real (-1), One];
      Inputs    : constant Real_Vector := V (1 .. 2);
   begin
      for Row in 1 .. 2 loop
         for Column in 1 .. 2 loop
            pragma Assert (Row_Dot (L, Column, Row_Of (L, Row), 1) = One);
            pragma Assert (Square_Entry (L, Row, Column) = One);
            pragma Loop_Invariant (for all Done in 1 .. Column => Square_Entry (L, Row, Done) = One);
         end loop;
         pragma
           Loop_Invariant
             (for all Done in 1 .. Row => (for all Column in 1 .. 2 => Square_Entry (L, Done, Column) = One));
      end loop;
      Theorem_3 (Block, L, Shift, Bound, Inputs);
      pragma Assert (Shift - Two * Bound = Curvature);
      Lemma_Block_Curvature (H, Block, One, Curvature, V);
      pragma Assert (Curvature * Dot (V, V) <= Curvature_Along (H, V));
   end Lemma_Curvature_Can_Hold;

end Theory.Example;

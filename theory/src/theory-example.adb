with SPARK.Big_Reals; use SPARK.Big_Reals;
with Theory.Algebra;  use Theory.Algebra;
with Theory.Dense;    use Theory.Dense;
with Theory.Theorems; use Theory.Theorems;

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

end Theory.Example;

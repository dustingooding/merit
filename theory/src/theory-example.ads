--  A problem that meets the preconditions of the theorems. Without it, the preconditions could contradict each other,
--  and then the theorems would say nothing.

package Theory.Example with SPARK_Mode, Ghost is

   --  Minimize x² - 4 x with x <= 0.9. The solution x = 1 violates the limit, so the limit moves to 1. The multiplier
   --  2.1 gives the residual 0.1. Curvature is 2. The point 0 is farther than 0.05 from the solution.
   procedure Lemma_Preconditions_Can_Hold
   with Global => null;

end Theory.Example;

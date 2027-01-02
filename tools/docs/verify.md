# Coil contract prover

`coil verify FILE` proves the contracts of a file: that a `requires` holds at each
call, and an `ensures`, `invariant` or `decreases` for every input. It runs
`coil-verify`, which `spool setup` installs beside `coil`, and that asks an SMT solver,
so it needs one: [z3](https://github.com/Z3Prover/z3) on `PATH`, or `--solver PATH`.

```
$ coil verify shapes.coil
FAILED   half: ensures result > 0  [shapes.coil:3:5]
         counterexample: x = 1

4 proved, 1 failed, 0 not proved
3 of 3 index bounds checks proved
```

- `FAILED` has an input that breaks the clause. The exit status is 1.
- `unknown` is a clause that may hold: the invariant of a loop says too little, a call
  may change something, or the solver had no time left. With `--strict` it is a failure
  too.
- `-v` lists what is proved as well, `--bounds` each index, `--fn PAT` only some
  functions, and `--smt` prints the questions.

`FILE.proof` lists what was proved, and builds leave those checks out while the file is
as it was. `--no-proof` does not write it.

What a contract is, and what builds do with a proof, is in coil-lang's
[contracts.md](https://github.com/ardax-corp/coil-lang/blob/main/docs/internals/contracts.md).

## The prover in Coil

`tools/verify` is the prover in Coil, on the compiler of coil-lang's `self-hosted/`.
Releases still hold the Rust one. Both take the same flags and report in the same way.
They differ in this:

- **Values.** `let b = a` of a `Vec` or a class is a second value in Coil. The Rust
  prover takes the two for one object and proves clauses that fail ([coil-lang#3954](https://github.com/ardax-corp/coil-lang/issues/3954)).
  The one in Coil has values as the language has them: only records and `shared class`
  objects can be one under two names.
- **`decreases`** is checked. The Rust one counts it as skipped, and its last line has
  that number.
- **Calls.** A call forgets only what the function may write to, which the compiler
  knows. A function that writes nothing gives the same for the same arguments.
- **`for` loops** over a range or a list end with all their turns made, so a clause about
  the last one can be proved.
- **Generic functions** are checked for any type at once.
- **Fields** that `new C(…)` sets are known after it.
- A class with private fields or an invariant has states that its own code never makes.
  An input that needs one is a possible counterexample and no failure.
- A counterexample also shows fields and cases: `c.n = 0`, `o is Some`.

### How it works

`prover::encode` goes through the typed tree of a function with a state: what each local
is, what is known of shared objects, and under which condition this point is reached. Each
check, the panic of a contract or an index, becomes a question: can the point be reached
and the clause not hold? `prover::terms` gives each term a name and writes down only
those that a question needs. `prover::solver` asks, four at once.

- Two ways that meet are one state again, with each value picked by the condition.
- A loop is cut at its head: what its body may change is anything, its clauses are
  assumed, and the body is gone through once.
- A call gives what its `ensures` says and nothing else. Its `requires` is a question.
- What nobody can say, such as a float or what a closure does, is any value. A
  counterexample that depends on one is only a possible one.

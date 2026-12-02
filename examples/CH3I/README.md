# Test system: CH3I on an ANN potential

A single quasi-classical trajectory of CH3I. Normal mode 1 starts in
v = 4, and all other modes start with zero-point energy. The trajectory
runs for 2000 velocity-Verlet steps on aenet ANN potentials for C, H and I.
The potentials are the ones used in the paper cited in the main README.
Use this example to check that your build works.

## Files

| file                    | contents                                              |
|-------------------------|-------------------------------------------------------|
| `f.dt`                  | VENUS input (the comments on each line explain the values) |
| `nn.in`                 | species, ANN files and starting geometry (Å)          |
| `C/H/I.pytorch.nn`      | aenet-PyTorch ANN potentials                          |
| `run.sh`                | runs VENUS and compares the result with the reference |
| `reference_energies.dat`| kinetic, potential and total energy every 10 cycles from the reference run |

## Running

```bash
cd examples/CH3I
./run.sh                 # or: sbatch run.sh
```

`run.sh` looks for the executable in this order: `$VENUS_EXE`, then
`./ven_nn.e`, then `../../bin/ven_nn.e` (the `make` output). It writes
`venus.out` and `energies.dat`, then compares the total energy at each
printed cycle with `reference_energies.dat`:

```
Compared 201 cycles: max |E_tot - E_ref| = 0.00e+00 kcal/mol
TEST PASSED
```

Different compilers, optimisation levels or BLAS libraries can change
the last digits. The test passes if the deviation is below
1e-3 kcal/mol. The total energy is conserved to about 1e-4 kcal/mol over
the run (−32163.04280 → −32163.04288 kcal/mol).

The run takes a few seconds on one core.

## Modifying the example

* **Longer runs or more trajectories:** change `NT, NS` on line 9 of `f.dt`.
  The reference comparison only covers the first 2000 cycles.
* **Exciting a different mode:** run a normal-mode analysis first
  (set `NSELT=-1` on line 6), find the mode you want, then put its
  quantum number in the `ANQA` line.
* **Geometry:** the coordinates in `f.dt` (`QZA`) and `nn.in` must
  describe the same atoms in the same order. The coordinate lines carry no
  `!` comments, because Fortran list-directed input doesn't allow them
  there.

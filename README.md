# VENUS–aenet interface

Fortran interface that lets the **VENUS** chemical-dynamics program use
**artificial-neural-network (ANN) potentials** from
[aenet](http://ann.atomistic.net) /
[aenet-PyTorch](https://github.com/atomisticnet/aenet-PyTorch).

At every integration step, aenet's atomic ANN potentials (`*.nn` files)
evaluate the energy and analytic forces used to propagate the
trajectories.

This repository contains **only the interface**. VENUS and aenet
aren't included; get them from their distributors.

> **Which VENUS?** The interface does **not** work with an unmodified
> VENUS. It needs a VENUS version with the ANN hooks described in
> [Adding the ANN hooks to VENUS](#adding-the-ann-hooks-to-venus). It was
> developed and tested with the NN-enabled VENUS used in the paper cited
> below; to obtain that version, please contact the authors. For any
> other VENUS version, add the hooks yourself (about 40 lines) and
> pass your list of source files to `make` with `VENUS_SRC`.

## Files

| file            | contents                                                        |
|-----------------|-----------------------------------------------------------------|
| `aenet_nnpot.f` | `NNpotgrad(ihcalc)`: loads the ANN potentials (first call), then returns energy and gradient of the current VENUS geometry |
| `Makefile`      | builds VENUS + interface + aenet into one executable            |
| `examples/CH3I` | test system: CH3I trajectory with ANN potentials and reference energies |

## Requirements

* VENUS source code with the ANN hooks (see below).
* aenet compiled as a library. Both the original aenet and
  aenet-PyTorch's `aenet_modified` work. Only the public `aenet` module
  API is used.
* A BLAS library (OpenBLAS, reference BLAS or Intel MKL).
* A Fortran compiler; it must be the same compiler used for aenet.
  Tested with gfortran 13.

## Building

```bash
# 1. aenet library
cd /path/to/aenet/src
make -f makefiles/Makefile.gfortran_serial lib    # -> libaenet.a, *.mod

# 2. VENUS + interface
cd /path/to/this/repo
make VENUS_DIR=/path/to/venus/src AENET_DIR=/path/to/aenet/src
```

The executable is `bin/ven_nn.e`. aenet is linked statically, so
`LD_LIBRARY_PATH` doesn't need to be set.

| variable    | default      | meaning                                         |
|-------------|--------------|-------------------------------------------------|
| `VENUS_DIR` | *(required)* | directory with the VENUS `*.f` sources and `SIZES` |
| `VENUS_SRC` | routine list of the NN-enabled VENUS | VENUS routines to compile (names without `.f`) |
| `AENET_DIR` | *(required)* | aenet `src` dir with `libaenet.a` and `*.mod`   |
| `FC`        | `gfortran`   | Fortran compiler                                |
| `FFLAGS`    | `-O2 -g`     | compiler flags                                  |
| `BLAS_LIBS` | `-lopenblas` | BLAS link line (MKL example in `Makefile`)      |
| `EXE`       | `ven_nn.e`   | executable name                                 |

`make clean` removes objects; `make distclean` also removes `bin/`.

### Testing the build

```bash
cd examples/CH3I && ./run.sh
```

This runs a 2000-step CH3I trajectory in a few seconds and compares
the energies with the reference run. It should end with
`TEST PASSED`. See [examples/CH3I](examples/CH3I/README.md).

A prebuilt Linux x86-64 executable is attached to the
[releases](https://github.com/akashpg1996/venus-aenet/releases). Copy it
into `examples/CH3I/`, or point `VENUS_EXE` at it.

For a VENUS version other than the NN-enabled one, list your routines
explicitly, for example:

```bash
make VENUS_DIR=$HOME/venus AENET_DIR=$HOME/aenet/src \
     VENUS_SRC="$(cd $HOME/venus && ls *.f | sed 's/\.f$//' | tr '\n' ' ')"
```

## Adding the ANN hooks to VENUS

`NNpotgrad` uses VENUS's standard `SIZES` include and the standard
common blocks `/QPDOT/` (`Q`, `PDOT`) and `/CONSTN/` (`C1`, `PI`). Three
additional common blocks carry the ANN data:

```fortran
c     ANN atom count, print flag, ANN energy (kcal/mol, set by NNpotgrad)
      common/mopvar1/nqm,mflag,totene
c     species symbol of each ANN atom (+ two unused 150-char strings)
      character*3 iatm(nda)
      character*150 key1,key2
      common/nnvar2/iatm,key1,key2
c     nn.in name, number of species, species, type ids, ANN files
      character*30 neural_infile
      character NNfile(nda)*30, atom_type(nda)*3
      integer tot_type, type_id(nda)
      common/nnfile/neural_infile,tot_type,atom_type,type_id,NNfile
```

Declare them identically wherever they're used, then make these four
changes. `NMO` is the number of atoms treated by the ANN, taken from the
potential-count line of the VENUS input; it must be visible in the main
program, `DVDQ` and `ENERGY`, for example through `/FORCES/`.

**1. Main program (`VENUS.f`): read `nn.in`** right after the
potential-count line (`NATOMS, NST, ...`) has been read:

```fortran
      if (NMO .gt. 0) then
         read(5,*) neural_infile,mflag
         open(11,file=neural_infile,status='old')
         read(11,*)                          ! TYPE
         read(11,*) tot_type
         do i=1,tot_type
            read(11,"(A3)") atom_type(i)
            type_id(i)=i
         enddo
         read(11,*)                          ! blank line
         read(11,*)                          ! NNFILES
         do j=1,tot_type
            read(11,"(A)") NNfile(j)
         enddo
         read(11,*)                          ! blank line
         nqm=NMO
         do k=1,NMO
            read(11,*) iatm(k),q(3*k-2),q(3*k-1),q(3*k)
         enddo
         close(11)
      endif
```

**2. `DVDQ`: forces.** Add this after all analytic potential terms and
**before** the final loop that sets `PDOT(I) = -PDOT(I)`:

```fortran
      if (NMO .gt. 0) then
         call NNpotgrad(1)
      endif
```

**3. `ENERGY`: potential energy.** Add this before `VZERO` is added to
`V`:

```fortran
      if (NMO .gt. 0) then
         V=V+totene*C1
      endif
```

**4. `FMTRX`: Hessian for normal-mode analysis.** The ANN provides no
analytic Hessian, so the force-constant matrix must come from finite
differences of the `DVDQ` gradients. If your `FMTRX` has a branch that
asks an electronic-structure code for the Hessian (in VENUS-MOPAC it's
controlled by `ngflag` and calls `mstart(2)`), replace the logic that
sets `ngflag` with:

```fortran
c     ANN potential: Hessian from finite differences of DVDQ gradients
      ngflag=.false.
```

and delete the electronic-structure call in that branch.

**Leftover calls.** Remove or replace any remaining calls into the
electronic-structure code your VENUS was coupled to, or the link step
will fail with undefined references. In VENUS-MOPAC that means `mstart`
in `DVDQ` (replaced in step 2) and `FMTRX` (step 4), and `thermo` in
`SELECT` (use `thermoven` instead). Also leave the MOPAC routines out of
`VENUS_SRC`.

With these changes, the VENUS input gets one extra line right after the
potential-count line: `'nn.in',1,` (configuration file name and print
flag).

These steps were checked by applying them to a VENUS-MOPAC source tree.
It then reproduced the reference CH3I trajectory of the NN-enabled VENUS
exactly.

### `nn.in` format

```
TYPE
3                  <- number of species
C                  <- species symbols (order defines the type index)
H
I

NNFILES
C.pytorch.nn       <- one ANN file per species, same order as TYPE
H.pytorch.nn
I.pytorch.nn
                   <- blank line
C   0.000  0.000  0.000      <- one line per ANN atom: species  x y z (Å)
...
```

## Notes and limitations

* aenet works in Å / eV. The interface converts energies to kcal/mol and
  forces to VENUS gradients.
* VENUS's automatic zero of the potential (`VZERO = 999`) doesn't include
  the ANN energy, so the reported potential energies are absolute ANN
  energies.
* `NNpotgrad` **overwrites** `PDOT`. The ANN is assumed to describe the
  whole system.
* The system is treated as an isolated cluster (no periodic boundary
  conditions).
* ANN file names (including any path) are limited to 30 characters.
* Errors (missing `.nn` file, species not in `nn.in`, aenet failure)
  stop the run with a message.

## Citing

If you use this interface, please cite:

* A. Gutal and M. Paranjothy, *Quasi-classical trajectory study of the
  CN⁻ + CH₃I reaction on a high-dimensional neural network PES*,
  J. Chem. Phys. **163**, 154302 (2025).
  doi: [10.1063/5.0296406](https://doi.org/10.1063/5.0296406)

and also VENUS and aenet:

* VENUS: W. L. Hase et al., *VENUS96: A General Chemical Dynamics
  Computer Program*, QCPE Bull. **16**, 43 (1996).
* aenet: N. Artrith and A. Urban, Comput. Mater. Sci. **114**, 135 (2016).
* aenet-PyTorch: J. López-Zorrilla et al., J. Chem. Phys. **158**,
  164105 (2023).

## License

The interface code in this repository is released under the MIT License
(see `LICENSE`). VENUS and aenet (MPL-2.0) aren't part of this
repository and keep their own licenses.

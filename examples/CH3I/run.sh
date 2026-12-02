#!/bin/bash
#SBATCH --job-name=CH3I_NN
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=2gb
#SBATCH --time=01:00:00
#SBATCH --output=run_%j.log
#
# CH3I test system for the VENUS-aenet interface.
# Run interactively with ./run.sh, or submit with sbatch run.sh.
#
# Executable search order:  $VENUS_EXE,  ./ven_nn.e,  ../../bin/ven_nn.e

cd "${SLURM_SUBMIT_DIR:-$(dirname "$0")}" || exit 1

if   [ -n "$VENUS_EXE" ];          then EXE=$VENUS_EXE
elif [ -x ./ven_nn.e ];            then EXE=./ven_nn.e
elif [ -x ../../bin/ven_nn.e ];    then EXE=../../bin/ven_nn.e
else
  echo "ven_nn.e not found: build it with make, copy it here, or set VENUS_EXE"
  exit 1
fi

export OMP_NUM_THREADS=${OMP_NUM_THREADS:-1}   # keep BLAS single-threaded

echo "Running $EXE < f.dt > venus.out"
"$EXE" < f.dt > venus.out || { echo "VENUS failed, see venus.out"; exit 1; }

# Compare the total energy with the reference run
awk '/CYCLE COUNT IS/{c=$5} /TOTAL ENERGY:/{print c, $3}' venus.out > energies.dat
awk 'NR==FNR { if ($1 !~ /^#/) ref[$1]=$4; next }
     ($1 in ref) { n++; d=$2-ref[$1]; if (d<0) d=-d; if (d>m) m=d }
     END { if (n==0) { print "No cycles in common with reference_energies.dat"; exit 1 }
           printf "Compared %d cycles: max |E_tot - E_ref| = %.2e kcal/mol\n", n, m
           if (m < 1e-3) print "TEST PASSED"; else { print "TEST FAILED"; exit 1 } }' \
    reference_energies.dat energies.dat

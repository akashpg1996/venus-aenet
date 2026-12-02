#=======================================================================
#  VENUS + aenet interface
#
#  Builds VENUS (from your own VENUS source directory) together with the
#  aenet ANN-potential interface in this repository.
#
#  Usage:
#    make VENUS_DIR=/path/to/venus/src AENET_DIR=/path/to/aenet/src
#    make ... BLAS_LIBS="-lblas"                  # reference BLAS
#    make clean | make distclean | make help
#
#  VENUS_DIR  directory with the VENUS sources (*.f) and include files
#             (at least SIZES). VENUS is NOT distributed here, and it
#             must contain the ANN hooks described in README.md.
#  VENUS_SRC  names (without .f) of the VENUS routines to compile. The
#             default is the routine list of the NN-enabled VENUS this
#             interface was developed with; for another VENUS version
#             give your own list, e.g.  make VENUS_SRC="VENUS DVDQ ..."
#  AENET_DIR  aenet "src" directory containing libaenet.a and the module
#             files (aenet.mod, geometry.mod, xsflib.mod, ...), built
#             with "make -f makefiles/Makefile.<config> lib".
#
#  The Fortran compiler MUST be the same one used to build aenet
#  (.mod files are compiler specific).
#=======================================================================

# ---- user settings ----------------------------------------------------
VENUS_DIR ?=
AENET_DIR ?=
FC        ?= gfortran
FFLAGS    ?= -O2 -g
LDFLAGS   ?=

# BLAS is required by aenet (dgemm/dgemv). Examples:
#   OpenBLAS : -lopenblas
#   Ref BLAS : -lblas
#   MKL      : -L$(MKLROOT)/lib/intel64 -lmkl_intel_lp64 -lmkl_core \
#              -lmkl_sequential -lpthread -lm -ldl
BLAS_LIBS ?= -lopenblas

EXE       ?= ven_nn.e
# -----------------------------------------------------------------------

# GNU make predefines FC=f77; treat that as "not set"
ifeq ($(origin FC),default)
  FC = gfortran
endif

BUILDDIR := build
BINDIR   := bin

AENET_LIB := $(AENET_DIR)/libaenet.a

# VENUS routines compiled from VENUS_DIR (override on the command line)
VENUS_SRC ?=ADAMSM ANGVEL AXT BAREXC CENMAS CUBEND DANGLE DMBE DVDQ  \
             EBOND EIGN EIGOUT ENERGY ENMODE vFDATE FGMTRX FINAL       \
             FINLNJ FMTRX GAMA GFINAL MPATHO GHOST GINROT GLPAR GPATH  \
             GRCONV GWRITE HALPHA HBEND HEXP HFD HNONB HOMOQP HTAU     \
             INITEBK INITQP LENJ LEPS1 LEPS2 LMEXCT LMODE MORSE MPATH  \
             NMODE ORTHAN PARSN2 PARTI POTEN RAND0 RAND1 RANDST READPT \
             RELAX ROTATE ROTEN ROTN RUNGEK RYDBG SELECT STRET SURF    \
             SYBMOL TEST TETRA THRMAN VENUS VRR VRT VSN2 VTT WEBOND    \
             WENMOD WLBOND STATPT HEIGHT CPUSEC RADAU SYMPLE lnb       \
             thermoven thermbath gasdev CRCO6 POTENZ verlet PRINFO     \
             MAINLZ

# aenet interface (this repository)
AENET_SRC := aenet_nnpot

# VENUS include files that exist in VENUS_DIR (rebuild when they change)
INCLUDES  := $(wildcard $(addprefix $(VENUS_DIR)/,SIZES SIZES.i result.f))

VENUS_OBJ := $(addprefix $(BUILDDIR)/,$(addsuffix .o,$(VENUS_SRC)))
AENET_OBJ := $(addprefix $(BUILDDIR)/,$(addsuffix .o,$(AENET_SRC)))
OBJ       := $(VENUS_OBJ) $(AENET_OBJ)

.PHONY: all help check clean distclean
.SUFFIXES:

all: check $(BINDIR)/$(EXE)

$(BINDIR)/$(EXE): $(OBJ) | $(BINDIR)
	$(FC) $(FFLAGS) -o $@ $(OBJ) $(AENET_LIB) $(BLAS_LIBS) $(LDFLAGS)
	@echo
	@echo "  Built $@"
	@echo

$(VENUS_OBJ): $(BUILDDIR)/%.o: $(VENUS_DIR)/%.f $(INCLUDES) | check $(BUILDDIR)
	$(FC) $(FFLAGS) -I$(VENUS_DIR) -J$(BUILDDIR) -c $< -o $@

$(AENET_OBJ): $(BUILDDIR)/%.o: %.f $(INCLUDES) | check $(BUILDDIR)
	$(FC) $(FFLAGS) -I$(VENUS_DIR) -I$(AENET_DIR) -J$(BUILDDIR) -c $< -o $@

check:
	@if [ -z "$(VENUS_DIR)" ] || [ ! -f "$(VENUS_DIR)/VENUS.f" ]; then \
	  echo "ERROR: set VENUS_DIR to the directory with the VENUS sources, e.g."; \
	  echo "       make VENUS_DIR=\$$HOME/venus/src AENET_DIR=\$$HOME/aenet/src"; exit 1; fi
	@if [ ! -f "$(VENUS_DIR)/SIZES" ]; then \
	  echo "ERROR: VENUS include file $(VENUS_DIR)/SIZES not found."; exit 1; fi
	@for f in $(VENUS_SRC); do \
	  if [ ! -f "$(VENUS_DIR)/$$f.f" ]; then \
	    echo "ERROR: $(VENUS_DIR)/$$f.f not found. Set VENUS_SRC to the"; \
	    echo "       routines of your VENUS version (see 'make help')."; \
	    exit 1; fi; done
	@if [ -z "$(AENET_DIR)" ]; then \
	  echo "ERROR: set AENET_DIR to the aenet 'src' directory, e.g."; \
	  echo "       make VENUS_DIR=... AENET_DIR=\$$HOME/aenet/src"; exit 1; fi
	@for f in libaenet.a aenet.mod geometry.mod xsflib.mod; do \
	  if [ ! -f "$(AENET_DIR)/$$f" ]; then \
	    echo "ERROR: $(AENET_DIR)/$$f not found."; \
	    echo "       Build aenet first:  cd $(AENET_DIR) && make -f makefiles/Makefile.gfortran_serial lib"; \
	    exit 1; fi; done

$(BUILDDIR) $(BINDIR):
	mkdir -p $@

help:
	@sed -n '2,26p' Makefile

clean:
	rm -rf $(BUILDDIR)

distclean: clean
	rm -rf $(BINDIR)

c=======================================================================
c  aenet_nnpot.f -- VENUS <-> aenet interface
c
c  Evaluates the potential energy and analytic forces of the NMO atoms
c  with aenet artificial-neural-network (ANN) atomic potentials
c  (aenet / aenet-PyTorch *.nn files) and hands them back to VENUS.
c
c  Contents
c    NNpotgrad(ihcalc) energy (totene, kcal/mol) and gradient (PDOT,
c                      VENUS internal units) of the current geometry.
c                      The ANN potentials are loaded on the first call.
c
c  Units: aenet works in Angstrom / eV; VENUS works in Angstrom /
c  kcal/mol (gradients scaled by C1 into internal units).
c=======================================================================

      SUBROUTINE NNpotgrad(ihcalc)
           use aenet
           use geometry, only:geo_update_bounds,
     *                            geo_get_bounds,
     *                            geo_recip_lattice,
     *                            recLattVec,
     *                            cooLatt
           use xsflib, only: latticeVec
      IMPLICIT DOUBLE PRECISION (A-H,O-Z)
      INCLUDE 'SIZES'
      INTEGER  J,k,l,m,count
      integer stat,i,n
      CHARACTER*30    FNAME
      character(3):: iatm(nda)
      character*150 keywd,keywrdfreq
      double precision   :: coo_i(3), E_i
      integer :: tot_type,type_i
      integer ::type_id(nda)
      character :: NNfile(nda)*30
      character :: atom_type(nda)*3
      double precision, dimension(3)   :: shift

      integer                 :: nnb
      logical*1    :: cartesian
      logical*1 :: pbc_in
      logical :: pflag=.true.

c     Persistent work arrays (allocated once on first call)
      double precision, allocatable, save :: coord(:,:)
      double precision, allocatable, save :: F(:,:)
      double precision, allocatable, save :: nbcoo(:,:)
      double precision, allocatable, save :: nbdist(:)
      integer,          allocatable, save :: nblist(:)
      integer,          allocatable, save :: nbtype(:)
      integer,          allocatable, save :: atom_types(:)
      integer,          allocatable, save :: atomType_orig(:)
      character(len=2), allocatable, save :: atom_ty(:)

c************************************************************************
      double precision, parameter :: EV_TO_KCAL = 23.060362D0
c************************************************************************

      COMMON/QPDOT/Q(NDA3),PDOT(NDA3)
      COMMON/CONSTN/C1,C2,C3,C4,C5,C6,C7,PI,HALFPI,TWOPI
      common/mopvar1/natom,mflag,totene
      common/nnvar2/iatm,keywd,keywrdfreq
      common/nnfile/fname,tot_type,atom_type,type_id,NNfile

      save pflag,count

c************************************************************************
c First-call-only initialization: ANN potentials, work arrays, type map
c************************************************************************
      if (pflag) then
         allocate(coord(3,natom), F(3,natom))
         allocate(nbcoo(3,natom), nbdist(natom), nblist(natom),
     *            nbtype(natom))
         allocate(atom_types(natom), atomType_orig(natom))
         allocate(atom_ty(tot_type))
         if (.not. allocated(cooLatt)) allocate(cooLatt(3,natom))

         do i=1,tot_type
            atom_ty(i) = adjustl(atom_type(i))
         enddo

c        Per-atom type IDs (1..tot_type, order of TYPE block in nn.in)
         do i=1,natom
            atomType_orig(i) = 0
            do k=1,tot_type
               if (trim(adjustl(iatm(i))) .eq. trim(atom_ty(k))) then
                  atomType_orig(i) = type_id(k)
               endif
            enddo
            if (atomType_orig(i) .eq. 0) then
               write(6,'(A,I6,A,A,A)') ' NNpotgrad: atom ', i,
     *            ' has species "', trim(iatm(i)),
     *            '" which is not listed in the TYPE block of nn.in'
               stop 'NNpotgrad: unknown atom species'
            endif
         enddo

c        Load one ANN potential per species (order of the TYPE and
c        NNFILES blocks in nn.in)
         call aenet_init(atom_ty, stat)
         if (stat .ne. AENET_OK) then
            write(6,'(A,I3)') ' NNpotgrad: aenet_init failed, stat=',
     *         stat
            stop 'NNpotgrad: aenet_init failed'
         endif
         do n = 1, tot_type
            call aenet_load_potential(n, trim(adjustl(NNfile(n))), stat)
            if (stat .ne. AENET_OK) then
               write(6,'(A,A,A,A,A,I3)') ' NNpotgrad: cannot load ',
     *            'ANN potential "', trim(NNfile(n)), '" for type ',
     *            trim(atom_ty(n))//', stat=', stat
               stop 'NNpotgrad: aenet_load_potential failed'
            endif
         enddo
         call aenet_print_info()

         count = 0
         pflag = .false.
      endif

c************************************************************************
c Per-call work
c************************************************************************

c     Current Cartesian coordinates (Angstrom) from VENUS Q array
      do j=1,natom
         do i=1,3
            coord(i,j) = Q((j-1)*3+i)
         enddo
      enddo

c     Bounding box for the isolated (non-periodic) cluster
      call geo_get_bounds(coord, latticeVec, shift)
      recLattVec(:,:) = geo_recip_lattice(latticeVec)
      cooLatt = matmul(recLattVec, coord)/(2.0d0*PI)
      call geo_update_bounds(cooLatt, latticeVec, recLattVec, shift)

c     Neighbor list (aenet's list has no update routine, so it is
c     rebuilt every call)
      cartesian = .true.
      pbc_in    = .false.
      call aenet_nbl_init(latticeVec, natom, atomType_orig, coord,
     *                    cartesian, pbc_in)

      call aenet_convert_atom_types(atom_ty, atomType_orig,
     *                              atom_types, stat)
      if (stat .ne. AENET_OK) stop 'NNpotgrad: atom type conversion'

      totene = 0.0d0
      F      = 0.0d0
      count  = count + 1

      do i=1,natom
         nnb = aenet_nnb_max
         call aenet_nbl_neighbors(i, nnb, nbcoo, nbdist, nblist, nbtype)

         coo_i(1:3) = coord(1:3,i)
         type_i     = atomType_orig(i)

         call aenet_atomic_energy_and_forces(
     *      coo_i, type_i, i, nnb, nbcoo, nbtype, nblist, natom,
     *      E_i, F, stat)
         if (stat .ne. AENET_OK) stop 'NNpotgrad: aenet evaluation'

         totene = totene + E_i
      enddo

      call aenet_nbl_final()

c     eV -> kcal/mol ; force (eV/A) -> VENUS internal units
c     NOTE: PDOT is overwritten (not accumulated), i.e. the ANN is
c     assumed to describe the whole system (NMO = NATOMS).
c     DVDQ later flips the sign (PDOT = -dV/dq).
      totene = totene*EV_TO_KCAL
      do l=1,natom
         do j=1,3
            pdot(3*(l-1)+j) = -F(j,l)*EV_TO_KCAL*C1
         enddo
      enddo

      END

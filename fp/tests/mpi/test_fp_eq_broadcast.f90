! Regression for TASK #617; call the production routine, not a copy.
program test_fp_eq_broadcast
  use mpi
  use libmpi, only: mtx_set_communicator_global
  use fpbroadcast, only: fp_eq_broadcast
  use plcomm, only: rr, bb, rip, ra, rkap, rdlt, rb
  use eqcom1_mod, only: nrgmax, nzgmax, npsmax, psipa, psi0, &
       raxis, zaxis, rg, zg, psirz, hjtrz, psips, ppps, ttps, teps, omps
  implicit none
  integer :: me, nprocs, ierr, failures, total

  call MPI_Init(ierr)
  call MPI_Comm_rank(MPI_COMM_WORLD, me, ierr)
  call MPI_Comm_size(MPI_COMM_WORLD, nprocs, ierr)
  if (nprocs < 2) then
     if (me == 0) print *, 'FAIL: at least two ranks required'
     call MPI_Abort(MPI_COMM_WORLD, 2, ierr)
  end if
  call mtx_set_communicator_global(MPI_COMM_WORLD)
  failures = 0
  call check_case(2, 4)
  call check_case(4, 2)
  call check_case(3, 3)
  call MPI_Allreduce(failures, total, 1, MPI_INTEGER, MPI_SUM, MPI_COMM_WORLD, ierr)
  if (me == 0) then
     if (total == 0) then
        print *, 'PASS: fp_eq_broadcast on', nprocs, 'ranks (3 grids)'
     else
        print *, 'FAIL: total failed checks =', total
     end if
  end if
  call MPI_Finalize(ierr)
  if (total /= 0) stop 1

contains
  subroutine check_case(nr, nz)
    integer, intent(in) :: nr, nz
    integer, parameter :: np = 3
    real(8), parameter :: flux_edge = 2d0, flux_axis = -1d0
    real(8) :: expected_r(nr), expected_z(nz), expected_psi(nr,nz), expected_hjt(nr,nz)
    real(8) :: p(np), sentinel, before_axis, before_edge
    integer :: i, j

    ! Independent expected data on each rank; no expectation is derived
    ! from the post-broadcast root. Integer-valued doubles compare exactly.
    expected_r = [(real(i,8), i=1,nr)]
    expected_z = [(real(2*i-nz-1,8), i=1,nz)]
    p = [(real(i,8), i=1,np)]
    do j=1,nz
       do i=1,nr
          expected_psi(i,j) = real(100*j+i,8)
          expected_hjt(i,j) = -expected_psi(i,j)
       end do
    end do
    ! Distinct rank-specific sentinels also catch excess communication
    ! into the unused part of the fixed-size ZG array when nr > nz.
    sentinel = 9000d0 + real(me,8)
    nrgmax=1; nzgmax=1; npsmax=1
    rr=sentinel; bb=sentinel; rip=sentinel; ra=sentinel
    rkap=sentinel; rdlt=sentinel; rb=sentinel
    raxis=sentinel; zaxis=sentinel; psipa=sentinel; psi0=sentinel
    rg=sentinel; zg=sentinel; psirz=sentinel; hjtrz=sentinel
    psips=sentinel; ppps=sentinel; ttps=sentinel; teps=sentinel; omps=sentinel
    if (me == 0) then
       nrgmax=nr; nzgmax=nz; npsmax=np
       rr=11d0; bb=12d0; rip=13d0; ra=14d0
       rkap=15d0; rdlt=16d0; rb=17d0; raxis=18d0; zaxis=19d0
       psipa=flux_edge; psi0=flux_axis
       rg(1:nr)=expected_r; zg(1:nz)=expected_z
       psirz(1:nr,1:nz)=expected_psi; hjtrz(1:nr,1:nz)=expected_hjt
       psips(1:np)=p; ppps(1:np)=p+10; ttps(1:np)=p+20
       teps(1:np)=p+30; omps(1:np)=p+40
    end if
    before_axis=psi0; before_edge=psipa

    call fp_eq_broadcast

    if (me == 0) then
       call check(psi0 == before_axis, 'root PSI0 preserved', nr, nz)
       call check(psipa == before_edge, 'root PSIPA preserved', nr, nz)
       call check(psipa-psi0 == before_edge-before_axis, 'root flux difference preserved', nr, nz)
    end if
    call check(nrgmax == nr .and. nzgmax == nz .and. npsmax == np, 'dimensions', nr, nz)
    call check(psi0 == flux_axis, 'PSI0', nr, nz)
    call check(psipa == flux_edge, 'PSIPA', nr, nz)
    call check(all([rr,bb,rip,ra,rkap,rdlt,rb,raxis,zaxis] == &
         [11d0,12d0,13d0,14d0,15d0,16d0,17d0,18d0,19d0]), 'other scalars', nr, nz)
    call check(all(rg(1:nr) == expected_r), 'RG active', nr, nz)
    call check(all(zg(1:nz) == expected_z), 'ZG active', nr, nz)
    call check(all(rg(nr+1:) == sentinel), 'RG inactive', nr, nz)
    call check(all(zg(nz+1:) == sentinel), 'ZG inactive', nr, nz)
    call check(all(psirz(1:nr,1:nz) == expected_psi), 'PSIRZ', nr, nz)
    call check(all(hjtrz(1:nr,1:nz) == expected_hjt), 'HJTRZ', nr, nz)
    call check(all(psips(1:np) == p), 'PSIPS', nr, nz)
    call check(all(ppps(1:np) == p+10), 'PPPS', nr, nz)
    call check(all(ttps(1:np) == p+20), 'TTPS', nr, nz)
    call check(all(teps(1:np) == p+30), 'TEPS', nr, nz)
    call check(all(omps(1:np) == p+40), 'OMPS', nr, nz)
  end subroutine check_case

  subroutine check(ok, field, nr, nz)
    logical, intent(in) :: ok
    character(*), intent(in) :: field
    integer, intent(in) :: nr, nz
    if (.not. ok) then
       failures = failures + 1
       print '(A,I0,A,I0,A,I0,2A)', 'FAIL rank=', me, ' grid=', nr, 'x', nz, ': ', field
    end if
  end subroutine check
end program test_fp_eq_broadcast

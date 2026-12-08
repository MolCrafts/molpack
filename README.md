# molpack

[![CI](https://img.shields.io/github/actions/workflow/status/MolCrafts/molpack/test.yml?label=CI)](https://github.com/MolCrafts/molpack/actions/workflows/test.yml)
[![crates.io](https://img.shields.io/crates/v/molcrafts-molpack?label=crates.io)](https://crates.io/crates/molcrafts-molpack)
[![PyPI](https://img.shields.io/pypi/v/molcrafts-molpack?label=PyPI)](https://pypi.org/project/molcrafts-molpack/)
[![License](https://img.shields.io/badge/license-BSD--3--Clause-blue)](LICENSE)

molpack builds initial configurations for molecular simulation. It places
copies of molecule templates in a region of space so that no two atoms overlap
and every geometric restraint is met. molpack is written in Rust and is used in
three forms that share one engine: a `molpack` executable that reads
Packmol-style `.inp` files, a Rust library (crate `molcrafts-molpack`, library
name `molpack`) and a Python package. Its rigid-body solver is a port of
[Packmol](https://m3g.github.io/packmol/); structures, regions and file formats
come from `molrs`, the Rust core of [molpy](https://github.com/MolCrafts/molpy).

Packing is usually done by Packmol, a standalone program driven by input files:
a system prepared in a script is written to disk, packed by a separate process
and read back. Its model is one of rigid bodies, and some systems are out of
reach of that model. In a dense polymer melt the chains interpenetrate, and no
downhill search over rigid placements arrives at such a state. molpack is built
to make packing an operation on the data model the rest of the tool chain
already uses: every interface lowers to the same targets, copy counts and
restraints, and a run takes and returns a `Frame`, while existing `.inp` files
keep working. Packing methods are peers behind one interface. Rigid-body GENCAN
descent, configurational-bias chain growth and lattice growth consume the same
targets and restraints, are judged by the same objective and return the same
result. The solvers construct geometry only; chemical information,
conformational priors and force fields are supplied by the caller.

molpack is under active development and has not reached 1.0. Public interfaces
may change between minor releases.

## Installing molpack

| Interface | Package | Install |
| --- | --- | --- |
| Command line | crates.io `molcrafts-molpack`, feature `cli` | `cargo install molcrafts-molpack --features cli` |
| Rust ≥ 1.91 | crates.io `molcrafts-molpack` | `cargo add molcrafts-molpack` |
| Python ≥ 3.12 | PyPI `molcrafts-molpack` | `pip install molcrafts-molpack` |

The crate enables no feature by default. `io` reads templates and writes the
output through the molrs file formats, `cli` builds the `molpack` executable
and implies `io`, and `rayon` evaluates the objective in parallel.

The Python wheel is built with `rayon` and without `io`: structures are loaded
with `molcrafts-molpy`, which is installed as a dependency, and passed to
molpack as frames. Wheels are built for CPython 3.12 and 3.13 on Linux and
macOS; other platforms build the source distribution with a Rust toolchain.

The registries currently carry release 0.4.0, whose Python package depends on
the retired `molcrafts-molrs` package. This README describes version 0.8.0 of
the source tree, which depends on molpy 0.20.1.

See the [installation chapter](https://docs.molcrafts.org/molpack/install/) for
the remaining details.

## Building from source

molpack is built against a [molpy](https://github.com/MolCrafts/molpy) checkout
placed next to this repository, at the revision recorded as `MOLPY_REF` in
`.github/partners.env`. The Rust toolchain is pinned by `rust-toolchain.toml`.
Build output goes to `../molpy/target`, which both repositories share.

```bash
git clone https://github.com/MolCrafts/molpack.git
git clone https://github.com/MolCrafts/molpy.git
cd molpack
git -C ../molpy checkout "$(sed -n 's/^MOLPY_REF=//p' .github/partners.env)"
cargo build --release --features cli
cargo test --locked --lib --features cli
cargo test --locked --doc --features cli
```

The Python wheel and the complete set of checks are run by
[`molci`](https://github.com/MolCrafts/molcrafts-ci), which needs Python 3.12
and uv:

```bash
uv sync --project python --locked --group dev --no-install-project --no-install-package molcrafts-molpy
uv run --project python molci verify
```

Both Python wheels, molpy and molpack, must be built from the same molpy
sources with the same compiler; a frame or region from a mismatched build is
refused with `ValueError`. [CONTRIBUTING.md](CONTRIBUTING.md) describes the
individual gates.

## Example

A packing job states the molecule templates, the number of copies of each and
the region each must stay in. As a Packmol-style script, run with
`molpack mixture.inp`, 1000 water and 400 urea molecules are packed into a
40 Å cube:

```text
tolerance 2.0
filetype pdb
output mixture.pdb

structure water.pdb
  number 1000
  inside box 0. 0. 0. 40. 40. 40.
end structure

structure urea.pdb
  number 400
  inside box 0. 0. 0. 40. 40. 40.
end structure
```

In Python the same job is written with frames and regions from molpy. The
engine is chosen by its class, and `run` returns a `State` that holds the
packed frame and the convergence measures:

```python
from pathlib import Path

import molpy
import molpack

water_frame = molpy.io.read_pdb(Path("water.pdb"))
urea_frame = molpy.io.read_pdb(Path("urea.pdb"))

box = molpy.core.Cuboid([0.0, 0.0, 0.0], [40.0, 40.0, 40.0])
water = molpack.Target(water_frame, count=1000).with_name("water").with_restraint(box)
urea = molpack.Target(urea_frame, count=400).with_name("urea").with_restraint(box)

result = molpack.GencanPack().run([water, urea], max_loops=400)
print(result.converged, result.fdist, result.frest)
packed = result.frame
```

The Rust library has the same shape. A target can also be built from bare
coordinates and radii:

```rust
use std::sync::Arc;
use molpack::{GencanPack, PackEngine, RegionRestraint, Target};
use molrs::core::Cuboid;
use ndarray::array;

let positions = [[0.0, 0.0, 0.0], [0.96, 0.0, 0.0], [-0.24, 0.93, 0.0]];
let radii = [1.52, 1.20, 1.20];

let cube = Cuboid::new(array![0.0, 0.0, 0.0], array![40.0, 40.0, 40.0]);
let target = Target::from_coords(&positions, &radii, 100)
    .with_name("water")
    .with_restraint(RegionRestraint(Arc::new(cube)));

let result = GencanPack::new()
    .with_tolerance(2.0)
    .with_precision(0.01)
    .with_seed(42)
    .run(&[target], 200)?;
```

The script and the Python passage are taken from
[`examples/pack_mixture`](examples/pack_mixture) and
[`python/examples/pack_mixture.py`](python/examples/pack_mixture.py); the Rust
passage is the example in the crate documentation. Lengths are in ångströms.

## Capabilities

- Packing engines
  - `GencanPack`: rigid-body packing by the Packmol algorithm, with
    restraint-only initial placement, per-type and all-type optimization
    phases, radius scaling, the `movebad` heuristic for stalled molecules and
    the GENCAN solver with its SPG and conjugate-gradient inner iterations
  - `CbmcGrow`: configurational-bias chain growth for polymers, with retraction
    and local relaxation
  - `LatticeGrow`: self-avoiding walks on a diamond lattice for melt densities
  - `Pipeline`: several engines run in sequence on one system, with repeat and
    guard combinators and post-stage invariants
  - Restart of `GencanPack` from the result of an earlier run
- Targets
  - Copy count, name, fixed position and orientation, centring mode, rotation
    bounds
  - Per-target and per-atom radii, short-range radii and overlap-penalty
    weights
  - All-atom and coarse-grained templates
- Restraints
  - Regions from molrs: sphere, cuboid, parallelepiped, half-space, cylinder,
    ellipsoid, closed triangle mesh, union of spheres, and their complements,
    intersections and unions
  - Restraints on a whole molecule or on a subset of its atoms, and global
    restraints applied to every target
  - Periodic boundaries: orthorhombic boxes and triclinic cells
  - Distribution matching over all copies of a species: Gaussian, exponential
    and tabulated profiles along a plane normal or around a point
  - `SelfSeparation`: a minimum centre-to-centre distance between copies
  - User-defined restraints in Rust and in Python
- Conformation
  - Growth priors: uniform, template and rotational-isomeric-state torsion
    distributions; template and worm-like-chain bond angles
  - In-loop optimizers over the molrs `Optimizer` trait, including
    `TorsionMcOptimizer`, a Metropolis sampler of rotatable bonds
- Packmol input
  - Global keywords: `tolerance`, `seed`, `filetype`, `output`, `nloop`, `pbc`,
    `cell`, `avoid_overlap`
  - Structure keywords: `number`, `center`, `centerofmass`, `fixed`, `radius`,
    `fscale`, `short_radius`, `short_radius_scale`, `atoms`
  - Restraint keywords: `inside` and `outside` with `box`, `cube`, `sphere`,
    `ellipsoid` and `cylinder`; `over`, `above` and `below` with `plane`
  - Unknown keywords are rejected
- File formats, through molrs
  - Read and write: PDB, XYZ and extended XYZ, MOL2, GRO, CIF, VASP POSCAR,
    XSF, Gaussian cube, LAMMPS data, LAMMPS dump
  - Read only: SDF and MOL, AMBER inpcrd
- Run control
  - Callbacks: progress report, LAMMPS-style log, early stop, extended XYZ
    trajectory, and user-defined callbacks in Rust and in Python
  - Seeded random number generation
  - Parallel objective evaluation with Rayon

## Documentation

- [The manual](https://docs.molcrafts.org/molpack/) is built from
  [`docs`](docs) with Zensical.
- [Concepts](docs/concepts.md) defines targets, restraints, engines, the
  pipeline, callbacks and the objective.
- [Packmol script](docs/cli/index.md) covers the executable, the
  [supported keywords](docs/cli/script-format.md) and the
  [file formats](docs/cli/formats.md). The script language itself is described
  in the [Packmol user guide](https://m3g.github.io/packmol/userguide.shtml).
- [Python](docs/python/index.md) and [Rust](docs/rust/index.md) guides cover
  targets, restraints, chain growth, periodic boundaries, callbacks and
  optimizers; the Python guide ends in an
  [API reference](docs/python/api-reference.md).
- [Rust API](https://docs.rs/molcrafts-molpack) is generated from the source.
- [Packmol parity](docs/packmol_parity.md) lists what is matched against
  Packmol and the accepted differences.
- [Architecture](docs/architecture.md) and [Extending](docs/extending.md)
  describe the module layout and how to add restraints, callbacks and
  optimizers.
- [Issue tracker](https://github.com/MolCrafts/molpack/issues) for bug reports
  and feature requests.

## Directory organization

- [`src`](src): The Rust library; `src/bin/molpack` is the command-line
  executable
- [`python`](python): The Python package `molcrafts-molpack`, imported as
  `molpack`: PyO3 bindings, tests and example scripts
- [`examples`](examples): Example programs in Rust with their input structures
  and `.inp` scripts
- [`docs`](docs): Sources of the manual

## Citing molpack

The rigid-body engine `GencanPack` is a port of the Packmol algorithm and of
its GENCAN solver. Work that uses it should cite the Packmol paper:

- L. Martínez, R. Andrade, E. G. Birgin and J. M. Martínez, "PACKMOL: A package
  for building initial configurations for molecular dynamics simulations",
  *J. Comput. Chem.* **30**, 2157–2164 (2009).
  <https://doi.org/10.1002/jcc.21224>

## Contributing

Contributions are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) describes the
development setup, the checks and the commit conventions; changes are submitted
as pull requests. Security issues should be reported as described in
[SECURITY.md](SECURITY.md).

## License

molpack is distributed under the [BSD 3-Clause License](LICENSE). The parts
ported from Packmol retain its MIT notice, reproduced in
[LICENSE-MIT](LICENSE-MIT).

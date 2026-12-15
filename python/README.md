# molcrafts-molpack

molcrafts-molpack is the Python package of
[molpack](https://github.com/MolCrafts/molpack#readme), which builds initial
configurations for molecular simulation: it places copies of molecule
templates in a region of space so that no two atoms overlap and every
geometric restraint is met. The package is imported as `molpack`. It is a
PyO3 extension that binds the Rust crate of the same name and reimplements
none of it: the packing engines (`GencanPack`, `CbmcGrow`, `LatticeGrow`,
`Pipeline`), `Target`, the collective restraints and the `.inp` script loader
are the Rust types.

The package defines no frame or region type of its own. A template is a
`molpy.core.Frame`, a region is a `molpy.core` region, and the result of a run
is returned as a frame, so structures are read and written with
[molpy](https://github.com/MolCrafts/molpy). The wheel is built with the
`rayon` feature of the crate and without `io`.

This page covers the Python package only. The engine, the command-line
program, the capabilities and the manual are described in the
[molpack README](https://github.com/MolCrafts/molpack#readme).

## Installing molcrafts-molpack

```bash
pip install molcrafts-molpack
```

The package needs Python 3.12 or later and installs NumPy and
`molcrafts-molpy` as dependencies. Wheels are built for CPython 3.12 and 3.13
on Linux and macOS; other platforms build the source distribution with a Rust
toolchain.

PyPI currently carries release 0.4.0, which depends on the retired
`molcrafts-molrs` package. Version 0.8.0, described here, depends on molpy
0.20.1 and is built from a source checkout; see
[Building from source](https://github.com/MolCrafts/molpack#building-from-source).

## Example

A water template is built in memory and 100 copies are packed into a 30 Å
cube. `run` returns a `State` that holds the packed frame and the convergence
measures:

```python
import molpy
import numpy as np

import molpack

frame = molpy.core.Frame(
    {
        "atoms": {
            "x": np.array([0.0, 0.9572, -0.2400], dtype=np.float64),
            "y": np.array([0.0, 0.0, 0.9266], dtype=np.float64),
            "z": np.zeros(3, dtype=np.float64),
            "element": ["O", "H", "H"],
        }
    }
)

water = (
    molpack.Target(frame, count=100)
    .with_name("water")
    .with_restraint(molpy.core.Cuboid([0.0, 0.0, 0.0], [30.0, 30.0, 30.0]))
)

result = molpack.GencanPack().run([water], max_loops=200)
print(result.converged, result.natoms, result.fdist, result.frest)
packed = result.frame
```

This is an excerpt from
[`examples/pack_water_cube.py`](https://github.com/MolCrafts/molpack/blob/master/python/examples/pack_water_cube.py).
Lengths are in ångströms.

## License

molcrafts-molpack is distributed under the
[BSD 3-Clause License](https://github.com/MolCrafts/molpack/blob/master/LICENSE).
The parts ported from Packmol retain its MIT notice, reproduced in
[LICENSE-MIT](https://github.com/MolCrafts/molpack/blob/master/LICENSE-MIT).

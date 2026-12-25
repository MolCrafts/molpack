# Contributing to molcrafts-molpack

Use the Rust toolchain in `rust-toolchain.toml`, Python 3.12 and uv. Clone
`MolCrafts/molpy` next to this repository as `../molpy`, then check out the
exact commit `.github/ci.toml` pins (`molci partners` does both). The native API requires molpy
0.20.1 on the 0.20 line. Both wheels must embed that same source and compiler;
foreign frame or region capsules raise `ValueError` when resolved.

```text
workspace/
├── molpy/
└── molpack/
```

## Setup and local checks

Once per machine the first line, once per clone the others:

```bash
uv tool install "molcrafts-ci @ git+https://github.com/MolCrafts/molcrafts-ci@v1"
uvx pre-commit install
molci partners   # clones ../molpy when it is missing
```

`scripts/ci.sh` holds the checks and `.github/ci.toml` says when each one runs.
Repeat one with `molci check rust`. `rust` runs clippy, the unit tests and the
doctests; `python` builds one non-editable molpy wheel and one molpack wheel from
the `../molpy` checkout and runs pytest and ty against them; `features` checks the
feature combinations and `docs` builds the manual. An existing `../molpy` is used
as it is, so keep it at the pinned commit.

## Hooks and CI

A commit runs rustfmt, Ruff and file hygiene on its own files. A push runs `rust`
and `python` when it affects them. `master` runs every check on Linux, then
`python` on macOS and Windows; a pull request from a fork gets the push checks on
Linux. The scheme is described in
[molcrafts-ci](https://github.com/MolCrafts/molcrafts-ci/blob/dev/docs/ci.md).
Never bypass hooks with `--no-verify`, and never merge a red pull request.

`release.yml` waits for a green run of exactly its commit on `master` before it
publishes. Preparing a change creates no release tag and publishes no package.

## Dependency pins

`.github/ci.toml` pins molpy for the checks, and `MOLPY_REF` in
`.github/partners.env` the same commit for `release.yml`; the `rust` check compares
them. Python takes molpy from the sibling checkout as an editable path source. To
update molpy, use a matching sibling worktree, change both pins, and refresh the
Cargo locks:

```bash
cargo update -w
cargo update --manifest-path python/Cargo.toml -w
```

## Code style

Rust behavior is tested next to its implementation. New public types implement
`Debug` and, where appropriate, `Clone`. Run the shared format, Clippy, Ruff and
type gates before pushing. Keep new units focused and reuse existing APIs.

## Adding a new restraint type

1. Add a struct under `src/restraint/` with semantically-named fields — alongside the existing geometric restraints in `src/restraint/geometric/`, or as a new submodule (see `src/restraint/profile/` for a composed example)
2. Implement `Restraint` (both `f` and `fg`; `fg` must match the gradient of `f`)
3. Re-export it from `src/restraint/mod.rs`, then from the crate root in `src/lib.rs`
4. Add a `#[cfg(test)]` unit test next to the struct — the restraint owns its own tests
5. Document it in `docs/concepts.md` under the restraint table

See the `extending` rustdoc chapter (`cargo doc --open`) for detailed tutorials.

## Commit messages

Follow [Conventional Commits](https://www.conventionalcommits.org/):

```
<type>: <short description>

<optional body>
```

Types: `feat`, `fix`, `refactor`, `docs`, `test`, `chore`, `perf`, `ci`

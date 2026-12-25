#!/usr/bin/env bash
# The checks of this repository; .github/ci.toml says when each one runs.
#
#   scripts/ci.sh rust       lock files, clippy, unit tests, doctests
#   scripts/ci.sh features   the crate and the CLI build with each feature set
#   scripts/ci.sh python     both wheels, pytest and ty against them
#   scripts/ci.sh docs       both wheels, the strict build of the manual
set -euo pipefail
cd "$(dirname "$0")/.."

# One molpy wheel and one molpack wheel, built from the same ../molpy and not
# editable, in python/.venv: capsules need matching sources and compilers.
python_env() {
    local wheels
    wheels=$(mktemp -d)
    uv sync --directory python --group dev --group doc --no-install-project --no-install-package molcrafts-molpy
    uv run --no-sync --directory python maturin build --locked --profile dev \
        --manifest-path ../../molpy/molpy/Cargo.toml --out "$wheels"
    uv run --no-sync --directory python maturin build --locked --profile dev --out "$wheels"
    uv pip install --python python/.venv --no-deps --force-reinstall "$wheels"/*.whl
    rm -rf "$wheels"
    uv run --no-sync --directory python python -I -c \
        'import molpy, molpack; assert "site-packages" in molpy.__file__ and "site-packages" in molpack.__file__'
}

rust() {
    # release.yml checks molpy out at the commit in partners.env, everything else
    # at the one in ci.toml.
    local ref
    ref=$(sed -n 's/^MOLPY_REF=//p' .github/partners.env)
    grep -q "^molpy = \"MolCrafts/molpy@$ref\"" .github/ci.toml || {
        echo ".github/partners.env and .github/ci.toml pin different molpy commits" >&2
        exit 1
    }
    diff <(grep '^channel' rust-toolchain.toml) <(grep '^channel' ../molpy/rust-toolchain.toml) || {
        echo "molpack and ../molpy must use the same Rust toolchain" >&2
        exit 1
    }
    cargo metadata --locked --format-version 1 >/dev/null
    cargo metadata --locked --format-version 1 --manifest-path python/Cargo.toml >/dev/null
    cargo clippy --locked --all-targets --all-features -- -D warnings
    cargo test --locked --lib --features cli
    cargo test --locked --doc --features cli
}

features() {
    cargo check --locked --all-targets --features cli
    cargo check --locked --lib --features cli
    cargo check --locked --no-default-features
    cargo check --locked --features rayon
}

python() {
    python_env
    PYTHONWARNDEFAULTENCODING=1 uv run --no-sync --directory python pytest -q
    if [ "$(uname)" = Linux ]; then
        uv run --no-sync --directory python ty check python tests examples
    fi
}

docs() {
    python_env
    uv run --no-sync --directory python zensical build --clean --strict -f ../zensical.toml
}

case "${1:-}" in
rust | features | python | docs) "$1" ;;
*)
    sed -n 's/^#   //p' "$0" >&2
    exit 2
    ;;
esac

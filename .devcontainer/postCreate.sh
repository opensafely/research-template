#!/bin/bash
set -euo pipefail

# Download and extract latest ehrQL source
wget https://github.com/opensafely-core/ehrql/archive/main.zip -P .devcontainer
unzip -o .devcontainer/main.zip -d .devcontainer/
rm .devcontainer/main.zip

# Install Python and create virtual environment
uv python install 3.14
uv venv --python 3.14 .venv

# Install OpenSAFELY CLI
uv pip install --python .venv/bin/python opensafely

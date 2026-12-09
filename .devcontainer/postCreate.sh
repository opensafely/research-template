#!/usr/bin/env bash
set -euo pipefail

PYTHON_IMAGE=ghcr.io/opensafely-core/python:v2
R_IMAGE=ghcr.io/opensafely-core/r:v2

TMP=$(mktemp -d)
TIMEFORMAT='%3R seconds'

cleanup() {
    wait || true

    for file in "$TMP/python.cid" "$TMP/r.cid"; do
        if [[ -s "$file" ]]; then
            docker rm "$(cat "$file")" >/dev/null || true
        fi
    done

    rm -rf "$TMP"
}

trap cleanup EXIT

sudo -v

# Download ehrQL in the background
(
    echo "Downloading ehrQL..."
    time wget -q \
        https://github.com/opensafely-core/ehrql/archive/main.zip \
        -O "$TMP/ehrql.zip"

    unzip -qo "$TMP/ehrql.zip" -d .devcontainer/
) &
ehrql_job=$!

# Pull images and create containers concurrently
(
    echo "Preparing Python image..."
    time docker create "$PYTHON_IMAGE" > "$TMP/python.cid"
) &
python_job=$!

(
    echo "Preparing R image..."
    time docker create "$R_IMAGE" > "$TMP/r.cid"
) &
r_job=$!

# Download dependency lists concurrently
wget -q \
    https://raw.githubusercontent.com/opensafely-core/python-docker/main/v2/dependencies.txt \
    -O "$TMP/python-deps.txt" &
python_deps_job=$!

wget -q \
    https://raw.githubusercontent.com/opensafely-core/r-docker/main/v2/dependencies.txt \
    -O "$TMP/r-deps.txt" &
r_deps_job=$!

# Wait for R image to configure CRAN repository
wait "$r_job"
r_container=$(cat "$TMP/r.cid")

sudo docker cp \
    "$r_container:/etc/apt/sources.list.d/cran.list" \
    /etc/apt/sources.list.d/cran.list

sudo docker cp \
    "$r_container:/etc/apt/trusted.gpg.d/cran_ubuntu_key.asc" \
    /etc/apt/trusted.gpg.d/cran_ubuntu_key.asc

# Combine Python and R system dependencies
wait "$python_deps_job"
wait "$r_deps_job"

cat "$TMP/python-deps.txt" "$TMP/r-deps.txt" \
    | sed 's/#.*//' \
    | awk 'NF' \
    | sort -u > "$TMP/dependencies.txt"

# Update APT once and install everything together
echo "Installing system dependencies..."

time sudo apt-get update

time xargs sudo apt-get install \
    --yes --no-install-recommends \
    < "$TMP/dependencies.txt"

# Configure R in the background
(
    echo "Configuring R..."

    sudo docker cp \
        "$r_container:/usr/lib/R/etc/Rprofile.site" \
        /usr/lib/R/etc/Rprofile.site

    sudo install -d \
        -o "$(id -u)" \
        -g "$(id -g)" \
        /usr/local/lib/R/site-library

    time docker cp \
        "$r_container:/usr/local/lib/R/site-library/." \
        /usr/local/lib/R/site-library/
) &
r_setup_job=$!

# Configure Python whilst R packages are being copied
echo "Configuring Python..."

time pip install virtualenv opensafely

python3 -m virtualenv .venv

wait "$python_job"
python_container=$(cat "$TMP/python.cid")

rm -rf .venv/lib

time docker cp \
    "$python_container:/opt/venv/lib" \
    .venv/

# Ensure all background tasks completed successfully
wait "$r_setup_job"
wait "$ehrql_job"

echo "OpenSAFELY development environment ready."#download and extract latest ehrql source
wget https://github.com/opensafely-core/ehrql/archive/main.zip -P .devcontainer
unzip -o .devcontainer/main.zip -d .devcontainer/
rm .devcontainer/main.zip

# install python and dependencies, set up virtualenv
sudo apt update
wget https://github.com/opensafely-core/python-docker/raw/refs/heads/main/v2/dependencies.txt -q -O - | sed 's/^#.*//' | sudo xargs apt-get install --yes --no-install-recommends
pip install virtualenv opensafely
python3 -m virtualenv .venv
# copy the docker image virtualenv library to the local virtualenv.
# this could alternatively be done with a bind mount (see below)
rm  -rf .venv/lib
docker container create --name python-v2 ghcr.io/opensafely-core/python:v2
docker cp python-v2:/opt/venv/lib .venv/
docker rm python-v2
## bind mount version - faster and less disk space but we need to consider
## implications for `docker pull`/`opensafely pull`
## and what happens if container is stopped/restarted
# rm  -rf .venv/lib/*
# docker run -it -d --name python-v2 --rm ghcr.io/opensafely-core/python:v2 bash
# mount=$(docker inspect python-v2 -f '{{.GraphDriver.Data.MergedDir}}')
# mount --bind -o ro "$mount/opt/venv/lib" .venv/lib


# install R and dependencies
docker create --name r-v2 ghcr.io/opensafely-core/r:v2
sudo docker cp r-v2:/etc/apt/sources.list.d/cran.list /etc/apt/sources.list.d/cran.list
sudo docker cp r-v2:/etc/apt/trusted.gpg.d/cran_ubuntu_key.asc /etc/apt/trusted.gpg.d/cran_ubuntu_key.asc
sudo apt update
wget https://raw.githubusercontent.com/opensafely-core/r-docker/refs/heads/main/v2/dependencies.txt -q -O - | sed 's/^#.*//' | sudo xargs apt-get install --yes --no-install-recommends
sudo docker cp r-v2:/usr/lib/R/etc/Rprofile.site /usr/lib/R/etc/Rprofile.site
# copy image R library to local R library
# this could alternatively be done with a bind mount (see below)
docker create --name r-v2 --rm ghcr.io/opensafely-core/r:v2
sudo docker cp r-v2:/usr/local/lib/R/site-library /usr/local/lib/R/
sudo chown -R vscode:vscode /usr/local/lib/R/site-library/
docker rm r-v2
## bind mount version - faster and less disk space but we need to consider
## implications for `docker pull`/`opensafely pull`
## and what happens if container is stopped/restarted
# docker rm r-v2
# docker run -it -d --name r-v2 --rm ghcr.io/opensafely-core/r:v2 bash
# mount=$(docker inspect r-v2 -f '{{.GraphDriver.Data.MergedDir}}')
# sudo mount --bind -o ro "$mount/usr/local/lib/R/site-library" /usr/local/lib/R/

# Expected structure of an exercise:
#
#   exercises/<name>/Main.hs         program       (just run <name>)
#   exercises/<name>/tests/Main.hs   tests         (just test <name>)
#
# Tests can import the modules located at the root of the exercise.

set positional-arguments

image     := "programming-in-haskell"
container := "programming-in-haskell"

# Lists the available recipes
[private]
default:
    @just --list

# Compiles and runs the tests of an exercise (exercises/<exercise>/tests)
test exercise="": (_validate "test" exercise "tests/Main.hs") _container (_exec exercise "tests/Main.hs")

# Compiles and runs the program of an exercise (exercises/<exercise>/Main.hs)
run exercise="": (_validate "run" exercise "Main.hs") _container (_exec exercise "Main.hs")

# Removes the project's container and images
clean:
    -docker rm -f {{container}}
    -docker image rm {{image}}
    -docker image prune -f --filter label=dockerfile.hash

# Checks the argument before touching Docker
_validate recipe exercise main:
    #!/usr/bin/env bash
    set -euo pipefail
    recipe=$1 exercise=$2 main=$3
    base="$PWD/exercises"

    error() {
        echo "Error: $1" >&2
        echo "Usage: just $recipe <exercise>" >&2
        echo "Available exercises:" >&2
        list=$(find "$base" -mindepth 1 -maxdepth 1 -type d -printf '  %f\n' | sort)
        echo "${list:-  (none)}" >&2
        exit 1
    }

    [[ -n $exercise ]] || error "no exercise given."
    # The resolved path must be inside exercises/ (blocks "..", "." and "/").
    path=$(realpath -m -- "$base/$exercise")
    [[ $path == "$base"/* && -d $path ]] || error "exercise '$exercise' does not exist in exercises/."

    folder=$(dirname -- "$main")
    [[ -d $path/$folder ]] || error "exercise '$exercise' does not have the folder '$folder'."
    [[ -f $path/$main ]] || error "file 'exercises/$exercise/$main' not found."

# Builds the image if it does not exist or if the Dockerfile has changed
_image:
    #!/usr/bin/env bash
    set -euo pipefail
    hash=$(sha256sum Dockerfile | cut -d' ' -f1)
    current=$(docker image inspect -f '{{{{ index .Config.Labels "dockerfile.hash" }}' {{image}} 2>/dev/null || true)
    if [[ $current != "$hash" ]]; then
        echo "==> Image missing or outdated; building..." >&2
        # The Dockerfile uses no files from the repository, so it is sent without a context.
        docker build -t {{image}} --label "dockerfile.hash=$hash" - < Dockerfile
    fi

# Creates the container if it does not exist or if it belongs to another image, folder or user
_container: _image
    #!/usr/bin/env bash
    set -euo pipefail
    config="$(docker image inspect -f '{{{{ .Id }}' {{image}})|$PWD|$(id -u):$(id -g)"
    if current=$(docker container inspect -f '{{{{ index .Config.Labels "config" }}' {{container}} 2>/dev/null); then
        [[ $current == "$config" ]] && exit 0
        echo "==> Container outdated; recreating..." >&2
        docker rm -f {{container}} >/dev/null
    else
        echo "==> Creating the container..." >&2
    fi
    docker create --name {{container}} --init \
        --label "config=$config" \
        --user "$(id -u):$(id -g)" \
        --mount "type=bind,source=$PWD,target=/workspace" \
        {{image}} >/dev/null
    # Removes the images left untagged by previous versions of the Dockerfile.
    docker image prune -f --filter label=dockerfile.hash >/dev/null

# Starts the container, compiles and runs the main file, and stops the container
_exec exercise main:
    #!/usr/bin/env bash
    set -euo pipefail
    exercise=$(realpath --relative-to="$PWD/exercises" -- "$PWD/exercises/$1")
    main=$2

    # There is a single container: without the lock, one run ending would take down the other.
    exec 9< exercises
    flock -n 9 || { echo "Error: an exercise is already running." >&2; exit 1; }

    trap 'docker stop -t 2 {{container}} >/dev/null' EXIT
    docker start {{container}} >/dev/null

    terminal=(-i)
    [[ -t 0 && -t 1 ]] && terminal+=(-t)

    # The artifacts stay in /build, inside the container, without cluttering the repository.
    docker exec "${terminal[@]}" -w "/workspace/exercises/$exercise" {{container}} \
        bash -c '
            set -e
            output="/build/$1/$2"
            mkdir -p "$output"
            echo "==> Compiling $1/$2" >&2
            ghc -v0 -Wall -i.:"$(dirname "$2")" -outputdir "$output" -o "$output/program" "$2"
            echo "==> Running $1/$2" >&2
            exec "$output/program"
        ' bash "$exercise" "$main"

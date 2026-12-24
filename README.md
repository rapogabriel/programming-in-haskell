# Programming in Haskell

Study repository for the book *Programming in Haskell*, by Graham Hutton.

- `exercises/`: exercises from the book
- `projects/`: separate projects, for deeper study

## Reading status

Currently on chapter 1: *Introduction*.

## Requirements

- [Docker](https://docs.docker.com/engine/install/)
- [just](https://just.systems)

There is no need to have GHC installed: everything is compiled and run in a container.

## Build and run

```sh
just run <exercise>    # compiles and runs the program
just test <exercise>   # compiles and runs the tests
just clean             # removes the container and the images
```

`<exercise>` is the name of a directory inside `exercises/`. The Docker image is built automatically on the first run, which takes a few minutes, and rebuilt when the `Dockerfile` changes.

Docker also keeps a build cache of a few GB, which `just clean` does not remove. To free it, run `docker builder prune -a`. This affects the cache of **all** projects on the machine, and the next build will download everything again.

---
name: Bug report
about: Something in MyDBA, its documentation or its deployment files does not work as described
labels: bug
---

## What happened

What you did, what you expected, and what happened instead.

## Which guide or file

For example `docs/install-kubernetes.md`, step 3, or `deploy/docker-compose/compose.yml`.

## Version

The image version you run (the `VERSION` file of this repository names the version these
files are for).

## mydba-selfcheck output

Paste the whole output of `mydba-selfcheck`, run inside the container
(see `docs/troubleshooting.md` in this repository, section "Start here: mydba-selfcheck"). Remove
nothing: it contains no passwords, keys, tokens or licence contents.

```json

```

## Container log

The log lines around the problem, including any line that starts with `FATAL`. Read them
before you paste them, and never paste a password or a licence file.

```text

```

For a security problem, do not open an issue: email support@mydba.dev
(see `SECURITY.md` in this repository).

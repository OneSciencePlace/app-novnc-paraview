# Changing app-novnc-paraview

How this app is put together, and where a change goes. It was made from
[app-novnc](https://github.com/OneSciencePlace/app-novnc) the way that
repository's
[`docs/build-your-own.md`](https://github.com/OneSciencePlace/app-novnc/blob/main/docs/build-your-own.md)
describes; read that first for the rules every desktop app keeps (the
supervisor's roles, `env -u OSP_APP_TOKEN`, no second network port, files in
the working directory). [how-it-works.md](how-it-works.md) explains this
image's own choices.

## A new ParaView release

ParaView comes from Kitware's Linux archive, pinned by its sha256, in the
`paraview` stage at the top of the `Dockerfile`:

```dockerfile
ARG PARAVIEW_VERSION=6.2.1
ARG PARAVIEW_SERIES=6.2
ARG PARAVIEW_SHA256=91eab8de…
```

1. Download the new archive from Kitware
   (`https://www.paraview.org/files/v<series>/`, the file
   `ParaView-<version>-MPI-Linux-Python<python>-x86_64.tar.gz`) and take its
   sha256: `shasum -a 256 <file>`. Kitware publishes only an `md5sum.txt` in
   the same folder; compare `md5sum <file>` (on a Mac, `md5 <file>`) with its
   line before trusting the download.
2. Change the three values. If the archive's Python changed, change
   `Python3.12` in the `ADD` line; if its examples folder moved, the README
   and [how-it-works.md](how-it-works.md) name it.
3. Build and read the log: `[build] WARNING: ParaView cannot find the
   libraries above` names a library the new release needs, to add to the
   `apt-get install` line.
4. The image's version follows ParaView's: `<version>-osp1` for the first
   release on a new ParaView, then `-osp2`… for a change of OSP's alone.

Ubuntu's own `paraview` package is older (6.0.1 in 26.04) and built on
Qt 5; the archive is what Kitware supports.

## A plugin

ParaView loads plugins it finds in the directories of `PV_PLUGIN_PATH` at
start. Install a plugin at build time, in a folder under `/opt`, and set
`PV_PLUGIN_PATH` to it with `ENV` in the `Dockerfile`. A plugin built for a
different ParaView version does not load; nothing may be downloaded when the
session starts.

## Another program on the desktop

Install it in the `Dockerfile`, add it to `config/fluxbox/fluxbox-menu`, and,
if it should open with the session, start it in `entrypoint.sh` as a `helper`
next to ParaView:

```bash
osp_spawn helper <name> <program name as /proc/<pid>/comm shows it> -- env -u OSP_APP_TOKEN <command>
```

Anything it serves goes on a Unix socket in `$OSP_APP_SOCK_DIR`, never a
network port. A program that needs OpenGL already has Mesa.

## Settings of your own

A setting users may change is an environment variable with a default in
`entrypoint.sh` (`: "${NAME:=value}"`), documented in the README and in
[how-it-works.md](how-it-works.md#variables). On OSP it is set in the app
form's **Parameters** -> **Environment variables** box, as `NAME=value`
([osp-app-setup.md](osp-app-setup.md)). Never put a secret in one.

## Test it, publish it

1. Build and run it on your own computer, with Docker and then Apptainer
   under OSP's run profile: [local-testing.md](local-testing.md).
2. Every push to `main` builds and publishes
   `ghcr.io/onescienceplace/app-novnc-paraview` and its `.sif`; a git tag
   `v<version>` releases it.
3. Ask OSP staff to add it to the portal.

## Keeping up with app-novnc

This copy does not change when app-novnc does. The shared session files come
from the `app-kit` image named on the `Dockerfile`'s first line: to take a fix
to them, change that line to the new kit version and digest, rebuild and
release.

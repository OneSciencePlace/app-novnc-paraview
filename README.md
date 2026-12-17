# app-novnc-paraview

ParaView, the data analysis and visualization program, on a Linux desktop
that runs in a container and shows up in a browser tab. ParaView opens with
the desktop, in the folder your data is in; a terminal has `pvpython` and
`pvbatch` for scripts.

It is built on [app-novnc](https://github.com/OneSciencePlace/app-novnc), the
desktop OSP's desktop apps start from, with ParaView 6.2.1 from Kitware's own
Linux build. This repository builds the image
`ghcr.io/onescienceplace/app-novnc-paraview` and its Apptainer copy,
`ghcr.io/onescienceplace/app-novnc-paraview-sif`.

## Try it

You need Docker. In a terminal, from the folder your data is in:

```bash
docker run --rm --user "$(id -u):$(id -g)" \
  -p 127.0.0.1:6080:6080 -e OSP_APP_BIND=0.0.0.0 \
  -v "$PWD:/data" \
  ghcr.io/onescienceplace/app-novnc-paraview:latest
```

`-v "$PWD:/data"` makes that folder the desktop's working directory: ParaView
opens files from it, and what you save there is still on your computer after
the container stops.

Among the first lines it prints is one like this:

```
[session] entry path: /?token=3f9c…
```

Open `http://localhost:6080` followed by that path, for example
`http://localhost:6080/?token=3f9c…`. Use `localhost`, not your computer's
address. The desktop appears in the tab, and ParaView a few seconds later.

The token in that link is a password for this one session. The container made
it up because you did not give it one; anyone with the link can use the
desktop, so don't share it.

To stop, press Ctrl+C in the terminal, or log out of the desktop (below).

The image is built for Intel and AMD processors. On a Mac with Apple Silicon,
add `--platform linux/amd64`; under emulation it may fail to start, and
ParaView would be very slow.

## Using the desktop

- **ParaView opens in the working directory.** File > Open starts there; save
  state files, screenshots and data there too. The home directory is private
  to the session and starts empty each time (it holds ParaView's settings).
- **ParaView's example data** is in the image, read-only, at
  `/opt/paraview/share/paraview-6.2/examples` (`can.ex2`,
  `disk_out_ref.ex2`, `headsq.vti`…): in File > Open, type that path in the
  file name box.
- **The desktop's menu:** right-click (or Control-click) the bar at the
  bottom of the screen, or click the desktop's background when ParaView is
  closed. **ParaView** starts it again, **Terminal** opens a terminal in the
  working directory, **Log out** ends the session.
- **Closing ParaView leaves the desktop**; the menu starts it again.
- **Closing the tab does not end the session.** Open the same link again and
  your windows are where you left them. This is on purpose: a dropped
  connection should not cost you your work.
- **To end the session:** **End session** in the box at the bottom right of
  the page (it asks first; the box also shows the time left), or **Log out**
  in the desktop's menu (it asks first). Ctrl+Alt+Del does the same without
  asking: from noVNC's side menu
  (the tab on the left edge, then the extra keys), since your own computer
  may catch it from the keyboard. Save your ParaView state first: logging out
  closes ParaView without asking.

### How fast it draws

There is no graphics card: ParaView draws with Mesa's software renderer
(llvmpipe), on the processor cores the session has. In a test on four cores, a
full-HD view of a surface of about 1.4 million triangles turned at about 2.5
frames a second, 5.5 million triangles at about 1, and volume rendering of a
201³ grid at about 2. More cores help; so does drawing less: a slice or a
contour rather than a whole volume, a coarser mesh, or ParaView's
level-of-detail settings (Edit > Settings > Render View), which draw a
simpler shape while you turn the view.

### Servers you start yourself

ParaView starts no network server of its own here. Some of its tools do when
you ask them to: **Catalyst > Connect** (Catalyst Live) waits for a
simulation on a port, and `pvserver`, `mpiexec` and `collaboration_server`
in the terminal listen on ports too. ParaView's client/server mode is not
needed in this desktop: ParaView already runs next to your data.

## On OSP

On OSP you start the app from the portal, which runs the container on a
cluster or cloud machine and gives you a private `https://` link to the
desktop. You don't run any commands, and the link works only for your session.
Everything else above applies the same way.

To set the app up in a portal yourself, follow
[docs/osp-app-setup.md](docs/osp-app-setup.md). How OSP runs the image (the
run options, the token) is in [docs/osp-portal.md](docs/osp-portal.md).

## Changing this app

A new ParaView release, a plugin, another program on the desktop:
[docs/build-your-own.md](docs/build-your-own.md). Build and test it on your
own computer: [docs/local-testing.md](docs/local-testing.md).

## Settings

Set these with `-e NAME=value` (Docker) or `--env NAME=value` (Apptainer). On
OSP, put them in the app form's **Parameters** -> **Environment variables**
box, as `NAME=value` ([docs/osp-app-setup.md](docs/osp-app-setup.md)).

| Variable | Default | What it does |
|---|---|---|
| `VNC_GEOMETRY` | `1920x1080` | the size of the desktop, in pixels |
| `LP_NUM_THREADS` | the session's cores | how many cores draw the picture |
| `VTK_SMP_MAX_THREADS` | the session's cores | how many cores ParaView's filters use |
| `OSP_APP_PORT` | `6080` | the port the desktop is served on |

The full list is in [docs/how-it-works.md](docs/how-it-works.md#variables).

## More documentation

| Document | For |
|---|---|
| [docs/build-your-own.md](docs/build-your-own.md) | changing this app: a new ParaView release, plugins, other programs |
| [docs/local-testing.md](docs/local-testing.md) | building the image and running it on your own computer, with Docker or Apptainer |
| [docs/osp-app-setup.md](docs/osp-app-setup.md) | setting the app up in an OSP portal, step by step |
| [docs/osp-portal.md](docs/osp-portal.md) | how OSP runs the image: the run options, the token, versions |
| [docs/how-it-works.md](docs/how-it-works.md) | the design: the gate, the sockets, the session's processes, ParaView in the image |
| [OVERVIEW.md](OVERVIEW.md) | the short description shown to users |
| [app-kit](https://github.com/OneSciencePlace/app-kit) | the shared session files (`web/README.md`) |
| [app-template](https://github.com/OneSciencePlace/app-template) | the skeleton of a new OSP app |

## Files

| File | What it is |
|---|---|
| `Dockerfile` | the image: Ubuntu, TigerVNC, noVNC, websockify, fluxbox, xterm, Mesa, ParaView from Kitware's Linux build, and the shared session files from `app-kit` |
| `entrypoint.sh` | starts the desktop, ParaView, the web bridge and the gate, and watches them |
| `config/paraview-desktop` | how the desktop starts ParaView: in the working directory, its window maximized |
| `config/fluxbox/fluxbox-menu` | the desktop's menu: ParaView, Terminal, Log out |
| `config/end-session` | Log out: ends the session, after asking |
| `.github/workflows/build-and-push.yml` | builds the image and its `.sif` on every commit to `main` and every release; the same file in every `app-*` repository |
| `docs/` | the documentation above |

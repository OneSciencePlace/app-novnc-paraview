# How app-novnc-paraview works

The design of the image, for people changing it. It is app-novnc's desktop
with ParaView on it; what it shares with app-novnc (the gate, the sockets, the
display, the scratch rules) is described in full in
[app-novnc's `docs/how-it-works.md`](https://github.com/OneSciencePlace/app-novnc/blob/main/docs/how-it-works.md),
and the shared session files in
[app-kit's `web/README.md`](https://github.com/OneSciencePlace/app-kit/blob/main/web/README.md)
(in the image at `/app/web/README.md`). This page says what is particular to
ParaView.

## The shape

The nginx gate listens on the session's one TCP port; behind it, everything is
a Unix socket in the session directory, `$OSP_APP_SOCK_DIR`:

```
browser ──▶ $OSP_APP_BIND:$OSP_APP_PORT     the gate (nginx)
                       │
                       ▼
            $OSP_APP_SOCK_DIR/app.sock      websockify, and noVNC's web pages
                       │
                       ▼
            $OSP_APP_SOCK_DIR/vnc.sock      Xvnc (the X server), with fluxbox, ParaView and xterm on it

            $OSP_APP_SOCK_DIR/dbus.sock     the desktop's session bus
```

## The session's processes

`entrypoint.sh` does not `exec` any of them. It stays and watches them
through the kit's `web/supervise.sh`:

| Process | Role | If it exits |
|---|---|---|
| Xvnc | the X server and VNC server, on `vnc.sock` | the session ends (`1`) |
| dbus-daemon | the session bus, on `dbus.sock`; a *helper* | nothing |
| fluxbox | the window manager; the session *leader* | logging out ends the session with `0`; dying, with `1` |
| ParaView | started through `paraview-desktop`; a *helper* | nothing: the desktop stays, and its menu starts ParaView again |
| xterm | a terminal; a *helper* | nothing |
| websockify | serves noVNC and bridges its websocket to `vnc.sock` | the session ends (`1`) |
| nginx | the gate | the session ends (`1`) |

Each runs in its own process group, so stopping it stops whatever it started.
On SIGTERM the session ends `143` (SIGINT, `130`). Cleanup stops everything in
reverse order of starting, Xvnc last, then removes the session directory.
Output from each process reaches the job's stderr with a `[name] ` prefix;
fluxbox's own messages go to `fluxbox.log` in the session directory.


**fluxbox is the leader, not ParaView.** A session ends with `0` four ways:
**End session** in the box at the bottom right of the page, **Log out** in the
desktop's menu (`end-session`, which asks first, then asks the supervisor to
end the session, as the page's End session does: SIGUSR1 to the pid in
`$OSP_APP_SOCK_DIR/supervisor.pid`), and fluxbox's Exit: **Exit** in fluxbox's
own menus and Ctrl+Alt+Delete (fluxbox's default binding). Closing ParaView only closes
ParaView.

## ParaView in the image

**Kitware's Linux build.** ParaView 6.2.1 is Kitware's own Linux archive
(`ParaView-6.2.1-MPI-Linux-Python3.12-x86_64.tar.gz`), checked against its
sha256 and unpacked into `/opt/paraview` in a build stage of its own, so the
870 MB archive is not a layer of the image. The folder carries everything
ParaView links: Qt 6, Python 3.12, MPICH, OSPRay, its own Mesa (unused here).
Its `bin/` is on `PATH`. Ubuntu 26.04's own `paraview` package is 6.0.1,
built on Qt 5. The image adds what the folder lacks: the xcb libraries Qt's
X11 plugin needs (without them the GUI does not start), `libXcursor`, fonts,
and Mesa.

**Software OpenGL.** ParaView needs OpenGL 3.2. Compute nodes rarely have a
graphics card, and Xvnc has none, so ParaView draws with Mesa's llvmpipe
(Ubuntu's Mesa: OpenGL 4.6), through Xvnc's GLX. llvmpipe draws with
`LP_NUM_THREADS` threads; the entrypoint sets that, and VTK's
`VTK_SMP_MAX_THREADS` for ParaView's filters, to `nproc`: the cores the job
may use under the scheduler's binding, not every core of the node, which on a
shared node would compete with other jobs. A value the job sets is kept.
Measured on a 4-core machine (`pvpython`, a full-HD view drawn off screen, four threads): contour surfaces
of 0.34, 1.4 and 5.5 million triangles turned at 4.4, 2.5 and 0.9 frames a
second; volume rendering of 101³ and 201³ grids at 2.6 and 2.3.

**How ParaView starts.** `paraview-desktop` (`config/paraview-desktop`) goes
to the working directory, maximizes ParaView's window once it appears
(`wmctrl`, through fluxbox), and `exec`s `/opt/paraview/bin/paraview
--no-mpi`. That is Kitware's launcher, which runs `paraview-real` and waits
for it, so the supervisor sees it as `paraview`. The desktop menu runs the
same script.

**Listeners.** ParaView's "builtin" server runs inside its own process, so
ParaView listens on nothing. `--no-mpi` keeps the GUI from starting MPI.
These start a server only when a user asks: Catalyst Live (**Catalyst > Connect**; port 22222 by default), `pvserver`
(11111), `collaboration_server`, `vrpn_server`, `mpiexec`. There is no Unix
socket option for ParaView's client/server connections, so that mode is not
part of this desktop; it is not needed when ParaView already runs next to the
data.

**The session bus.** Qt looks for a D-Bus session bus. It runs on
`$OSP_APP_SOCK_DIR/dbus.sock`, its address is exported even if it did not
start, and the image has no `dbus-launch` (no `dbus-x11`) and no
accessibility bus.

**Where ParaView writes.** Its settings (`ParaView-UserSettings.json`, its
`.ini`) are in `~/.config/ParaView`, in the session's home: small, private,
and kept between sessions only with a persistent home. Caches (Mesa's shader
cache, fontconfig, Qt) follow `XDG_CACHE_HOME`, which the kit's
`session-env.sh` puts under `$TMPDIR/<session directory name>/cache`, beside
the job's other bulk files. The user's data, state files and screenshots go
in the working directory.

**Nothing seeded.** The image copies nothing into the home or the working
directory. ParaView's example data stays read-only in
`/opt/paraview/share/paraview-6.2/examples`.

**A GPU, later.** On a node with a GPU, VirtualGL's EGL back end could send
ParaView's OpenGL to the GPU (`vglrun -d egl`, with `--nv` in the app
definition) and hand the picture to Xvnc, with no X server on the GPU. Not in
this version.

## The desktop

- **fluxbox's menu** (`config/fluxbox/fluxbox-menu`, installed as
  `/etc/X11/fluxbox/fluxbox-menu`): ParaView, Terminal, Log out. A user's own
  `~/.fluxbox/menu`, made on first start, includes it, so a change in the
  image reaches persistent homes too.
- **A left click on the background opens the menu**, as does a right click
  (fluxbox's default left click only hides it): from a Mac trackpad, a right
  click often does not reach the desktop through noVNC. With ParaView
  maximized the background is hidden, so **a right click or a Control-click
  on the toolbar** at the bottom opens the menu too (`OnToolbar` lines added
  to `/etc/X11/fluxbox/keys`); a plain left click there still switches
  windows. Ctrl+Alt+Delete from a Mac needs noVNC's side menu.
- **xterm** opens in the working directory, with ParaView's tools on `PATH`.

## Variables

| Variable | Default | Meaning |
|---|---|---|
| `OSP_APP_PORT` | `6080` | the one TCP port: the gate's |
| `OSP_APP_BIND` | `127.0.0.1` | the address the gate listens on; `0.0.0.0` only for a local `docker run -p`, or inside a Docker job's own network |
| `OSP_APP_TOKEN` | made up, and printed | the session's token, from the environment |
| `OSP_APP_TOKEN_NAME` | `token` | the URL parameter the token arrives in (`A-Z a-z 0-9 _`) |
| `OSP_APP_HEALTH_PATH` | `vnc.html` | what the gate's `/healthz` asks websockify for |
| `VNC_GEOMETRY` | `1920x1080` | the desktop's size |
| `VNC_DISPLAY` | not set | the X display number; not set, the entrypoint finds a free one |
| `LP_NUM_THREADS` | `nproc` | threads Mesa's software renderer draws with |
| `VTK_SMP_MAX_THREADS` | `nproc` | threads ParaView's filters use |
| `OSP_APP_USER` | `ospuser` | the user name added under `docker run --user <uid>:0` ([local-testing.md](local-testing.md#why---user)) |

`OSP_APP_SOCK_DIR` is set by `session-env.sh`. `OSP_WORK_DIR` is set by the entrypoint (the working directory it
started in) for `paraview-desktop`.

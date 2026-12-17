# The shared session files (web/: the session contract, the token gate, the
# supervisor) come from the kit image, app-kit, rather than a copy kept in
# this repo: a fix to them reaches this image by bumping this line.
FROM ghcr.io/onescienceplace/app-kit:1.6.0@sha256:def7be825c351c0ab11883f92a7b88413494e200bb0fcc96b58dfcbfbf881ec8 AS kit

# ParaView, Kitware's own Linux build: the GUI, pvpython, pvbatch, pvserver,
# with its own Qt 6, Python 3.12, MPICH and OSPRay, all under one folder.
# Downloaded and unpacked in a stage of its own, so the 870 MB archive is not
# a layer of the image; only the unpacked folder is copied below. The checksum
# is the archive's sha256, read from a download of it (Kitware publishes only
# an md5sum.txt beside it). A new ParaView release: change all three values.
FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd AS paraview
ARG PARAVIEW_VERSION=6.2.1
ARG PARAVIEW_SERIES=6.2
ARG PARAVIEW_SHA256=91eab8deadb0314856c8780fb7ccb272515cfc4bac417766103cb658ec8be7f5
ADD --checksum=sha256:${PARAVIEW_SHA256} \
    https://www.paraview.org/files/v${PARAVIEW_SERIES}/ParaView-${PARAVIEW_VERSION}-MPI-Linux-Python3.12-x86_64.tar.gz \
    /tmp/paraview.tar.gz
RUN mkdir -p /opt/paraview \
    && tar -xzf /tmp/paraview.tar.gz -C /opt/paraview --strip-components=1 --no-same-owner \
    && rm /tmp/paraview.tar.gz \
    && chmod -R a+rX,go-w /opt/paraview

FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd

ENV DEBIAN_FRONTEND=noninteractive

# Xvnc (the X server), noVNC (the browser client), websockify (the bridge
# between them), a small window manager, and the gate's two dependencies, as
# in app-novnc. bash is the entrypoint's shell (web/supervise.sh needs
# `wait -n`); it is in the base image already and listed so that stays true.
#
# feh is not optional scenery: fluxbox's default style carries a `background:`
# directive, which makes it shell out to fbsetbg, which needs one of feh /
# Esetroot / display / hsetroot to exist. With none of them installed fbsetbg
# pops its complaint up as an xmessage dialog ON THE DESKTOP -- the first
# thing a user sees through noVNC.
#
# For ParaView:
#   - Mesa: OpenGL in software (llvmpipe), through Xvnc's GLX. ParaView needs
#     OpenGL 3.2; Ubuntu 26.04's Mesa gives 4.6. mesa-utils for glxinfo.
#   - Qt 6's X11 platform plugin needs these xcb libraries, which ParaView's
#     folder does not carry (without them the GUI does not start), and VTK
#     loads libXcursor for its cursors.
#   - libgomp1: GCC's OpenMP runtime, which paraview-real links (the first
#     docker run stopped at "libgomp.so.1: cannot open shared object file").
#   - fonts: Qt finds none without fontconfig and a font.
#   - dbus-daemon: the session bus, on a socket in the session directory (the
#     entrypoint). Not dbus-x11: the entrypoint starts the bus itself.
#   - wmctrl: maximizes ParaView's window (paraview-desktop).
RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates bash \
        tigervnc-standalone-server tigervnc-common xauth \
        novnc websockify \
        fluxbox xterm x11-utils feh wmctrl \
        nginx-light gettext-base \
        dbus-daemon \
        libgl1 libglx-mesa0 libgl1-mesa-dri libegl1 libegl-mesa0 libopengl0 mesa-utils \
        libxcb-cursor0 libxcb-icccm4 libxcb-image0 libxcb-keysyms1 libxcb-render-util0 libxcursor1 \
        libgomp1 \
        fontconfig fonts-dejavu-core \
    && rm -rf /var/lib/apt/lists/*

COPY --from=paraview /opt/paraview /opt/paraview

# Warn at build if a package lacks what the entrypoint depends on (what the
# gate and the supervisor need is checked by the kit's check-deps.sh, once
# web/ is in place below). A warning, not a failed build: an
# image without them builds, and its sessions fail at start-up.
#   - Xvnc must listen for RFB on a Unix socket (rfbunixpath). TigerVNC's help
#     lists its parameters without the leading dash.
#   - websockify must listen on a Unix socket (--unix-listen).
#   - dbus-daemon runs the session bus on a socket the entrypoint names.
#   - ParaView's GUI and its X11 platform plugin must find every library
#     they link.
RUN Xvnc -help 2>&1 | grep -q rfbunixpath \
        || echo "[build] WARNING: Xvnc has no rfbunixpath option: sessions will not start" >&2; \
    websockify --help 2>&1 | grep -q -- '--unix-listen' \
        || echo "[build] WARNING: websockify has no --unix-listen option: sessions will not start" >&2; \
    command -v dbus-daemon >/dev/null \
        || echo "[build] WARNING: no dbus-daemon: the desktop's session bus will not start" >&2; \
    [ -x /opt/paraview/bin/paraview ] && [ -x /opt/paraview/bin/paraview-real ] \
        || echo "[build] WARNING: ParaView is not in /opt/paraview/bin: the desktop will have no ParaView" >&2; \
    _missing="$(for f in /opt/paraview/bin/paraview-real /opt/paraview/bin/pvpython-real \
                         /opt/paraview/plugins/platforms/libqxcb.so \
                         /opt/paraview/plugins/xcbglintegrations/*.so; do \
                    [ -e "$f" ] && ldd "$f" 2>/dev/null; done | awk '/not found/ {print $1}' | sort -u)"; \
    if [ -n "$_missing" ]; then printf '  %s\n' $_missing >&2; \
        echo "[build] WARNING: ParaView cannot find the libraries above: its window will not open" >&2; fi; \
    echo "[build] Xvnc, websockify, dbus-daemon and ParaView checked"

WORKDIR /app

# noVNC's landing page is vnc.html and it needs query parameters to connect on
# its own. The gate strips the query string after the token exchange, so bake
# the parameters into an index page instead of relying on the URL.
RUN printf '%s\n' \
      '<!doctype html><title>ParaView</title>' \
      '<meta http-equiv="refresh" content="0; url=vnc.html?autoconnect=true&resize=remote&reconnect=true">' \
      > /usr/share/novnc/index.html

# The X server needs this to exist before it can create its socket, and it
# will not create it itself as a non-root user.
RUN mkdir -p /tmp/.X11-unix && chmod 1777 /tmp/.X11-unix

# The desktop, all of it system defaults, none of it copied into the home:
#   - fluxbox's menu (ParaView, Terminal, Log out). A user's own
#     ~/.fluxbox/menu, made on first start, includes this file, so a change
#     here reaches persistent homes too.
#   - a left click on the background opens the menu too (fluxbox's default
#     only hides it): from a Mac trackpad, a right click often does not reach
#     the desktop through noVNC. And a right click, or Control and a click, on
#     the toolbar at the bottom opens it: with ParaView maximized the
#     background is hidden, and the toolbar is always in view. ~/.fluxbox/keys
#     is a copy of this file made on first start, so a home made before this
#     change keeps its own bindings.
#   - paraview-desktop: how the entrypoint and the menu start ParaView.
#   - end-session: Log out, after asking.
COPY config/fluxbox/fluxbox-menu /etc/X11/fluxbox/fluxbox-menu
COPY config/paraview-desktop /usr/local/bin/paraview-desktop
COPY config/end-session /usr/local/bin/end-session
RUN sed -i 's/^OnDesktop Mouse1 :HideMenus$/OnDesktop Mouse1 :RootMenu\nOnDesktop Control Mouse1 :RootMenu/' /etc/X11/fluxbox/keys \
    && grep -qx 'OnDesktop Mouse1 :RootMenu' /etc/X11/fluxbox/keys \
    && printf '%s\n' 'OnToolbar Mouse3 :RootMenu' 'OnToolbar Control Mouse1 :RootMenu' >> /etc/X11/fluxbox/keys \
    && chmod 0644 /etc/X11/fluxbox/fluxbox-menu \
    && chmod 0755 /usr/local/bin/paraview-desktop /usr/local/bin/end-session

# Read-only .sif, run as the invoking user: everything writable lives in /tmp
# or the working directory. XDG_RUNTIME_DIR is not set here: the entrypoint
# puts it inside the session directory. LANG: Qt wants a UTF-8 locale and
# says so on every start under plain C. ParaView's programs (paraview,
# pvpython, pvbatch, pvserver) on PATH, for the terminal.
ENV HOME=/tmp \
    XDG_CACHE_HOME=/tmp/.cache \
    LANG=C.UTF-8 \
    PATH=/opt/paraview/bin:$PATH

# VNC has no URL-token auth, so the nginx gate owns OSP_APP_PORT and
# websockify sits behind it on a Unix socket.
# OSP_APP_TOKEN_NAME is deliberately NOT an ENV here. Its value is a parameter
# name, not a secret, but BuildKit's SecretsUsedInArgOrEnv check matches on
# the word TOKEN and warns. web/session-env.sh already defaults it to `token`.
# OSP_APP_BIND defaults to 127.0.0.1 in web/session-env.sh; a local
# `docker run -p` needs -e OSP_APP_BIND=0.0.0.0.
ENV OSP_APP_PORT=6080 \
    VNC_GEOMETRY=1920x1080
# VNC_DISPLAY is deliberately unset: entrypoint.sh walks :1, :2, ... for a
# free one, because display numbers are global to the node when /tmp is
# shared. Set it at run time only to demand a specific number.
EXPOSE 6080

# /etc/passwd group-writable so entrypoint can add an entry for the runtime uid
# when run as `--user "$(id -u):0"`. Harmless otherwise, and read-only under
# Apptainer, which supplies the entry itself.
RUN chmod g=u /etc/passwd /etc/group

COPY --from=kit /app/web/ /app/web/
RUN /app/web/check-deps.sh
COPY entrypoint.sh /app/entrypoint.sh
# Explicit modes. COPY preserves the build context's permissions, so a checkout
# made under a restrictive umask yields 0600/0700 files that the runtime user --
# `docker run --user`, or any user at all under Apptainer -- cannot even read.
# Git only tracks the exec bit, so this is not something the repo can guarantee.
# The kit's files arrive with their modes set.
RUN chmod -R a+rX /app && chmod 0755 /app/entrypoint.sh

# Setuid and setgid bits stripped, after the last package install.
RUN find / -xdev -perm /6000 -type f -exec chmod a-s {} + || true

# /data is a mount point. Make it writable by whoever runs the container, so a
# run without a bind mount still works for a non-root user.
RUN mkdir -p /data && chmod 1777 /data

WORKDIR /data

ENTRYPOINT ["/app/entrypoint.sh"]

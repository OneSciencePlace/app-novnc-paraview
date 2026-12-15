# ParaView Desktop

## What it is

ParaView, the open-source program for analyzing and visualizing scientific
data, on a Linux desktop that runs on a remote machine and appears in your
browser tab. ParaView opens with the desktop, in the folder that holds your
data.

Nothing is installed on your side. Any modern browser works, and the session
survives you closing the tab: reopen the link and your windows are where you
left them.

## Use cases

- Looking at simulation or experiment results where they were written, on a
  cluster, rather than copying them to your own computer first.
- Building a visualization interactively, then saving its state or a Python
  script to run again with `pvbatch`.
- Teaching or learning ParaView without installing it.

## What's included

- ParaView 6.2.1 (Kitware's own build), with its Python tools `pvpython` and
  `pvbatch` in a terminal.
- ParaView's example data sets.
- A small desktop with a menu to reopen ParaView, open a terminal, or log out.

The machine running it usually has no graphics card, so ParaView draws in
software, on the session's processor cores: fine for meshes up to a few
million cells, slower for very large data and for volume rendering.

## Where it can run

- **On your own computer**, through Docker.
- **On a research cluster**, through Apptainer/Singularity, as an interactive
  job on a compute node.
- **Through a science gateway**, which starts the session and hands you the
  link.

## Getting started

Start the container and open the private link it prints. The desktop appears in
the tab, and ParaView a few seconds later.

Through a gateway the link comes to you directly.

Closing the tab leaves the session running, which is intentional: a dropped
connection should not cost you your work. Ending a session is therefore a
separate, deliberate act; how depends on how it was started, and the
repository's README covers it.

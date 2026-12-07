# docker-sandbox-herdr

A Docker Sandboxes (`sbx`) template: the official OpenCode template
(`docker/sandbox-templates:opencode`) plus [herdr](https://github.com/herdrdev/herdr).
The sandbox starts `herdr` instead of `opencode`, and you run OpenCode sessions inside herdr panes.

The image also has herdr's OpenCode integration installed, so herdr shows each
OpenCode pane as `working`, `blocked`, `done` or `idle` and can resume its session.

## Build

The sandbox daemon pulls templates from a registry, so push the image there:

```bash
docker build -t <you>/sbx-herdr:latest --push .
sbx run --template docker.io/<you>/sbx-herdr:latest opencode
```

Or load it locally without a registry:

```bash
docker build -t sbx-herdr:local .
docker image save sbx-herdr:local -o sbx-herdr.tar
sbx template load sbx-herdr.tar
sbx run -t sbx-herdr:local opencode
```

## Use

herdr opens a workspace with a shell pane. Run `opencode` in any pane, or split
panes and run several. Agents (or you) can also spawn them from the CLI:

```bash
herdr pane split --current --direction right    # new shell pane
herdr agent start oc2 --kind opencode --pane <pane_id>
herdr agent list
```

`ctrl+b q` detaches; run `herdr` again to reattach.

## Updating herdr

Bump `HERDR_VERSION` and the two `HERDR_SHA256_*` build args in the
`Dockerfile` (checksums of `herdr-linux-x86_64` and `herdr-linux-aarch64` from the
[release page](https://github.com/herdrdev/herdr/releases)).

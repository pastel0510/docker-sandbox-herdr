# docker-sandbox-herdr

> [!NOTE]
> This repository is entirely LLM-generated: the code, workflows, tests, docs and commit
> history were written by Claude (Anthropic) via Claude Code, under human direction.

A Docker Sandboxes (`sbx`) template: the official OpenCode template
(`docker/sandbox-templates:opencode-*`) plus [herdr](https://github.com/herdrdev/herdr).
The sandbox starts `herdr` instead of `opencode`, and you run OpenCode sessions inside herdr panes.

The image also has herdr's OpenCode integration installed, so herdr shows each
OpenCode pane as `working`, `blocked`, `done` or `idle` and can resume its session.

## Run it

CI publishes the image to GHCR for `linux/amd64` and `linux/arm64`:

```bash
sbx run --template ghcr.io/pastel0510/docker-sandbox-herdr:latest opencode
```

Tags:

| Tag | Meaning |
| --- | --- |
| `latest` | newest build of the default branch |
| `herdr-<ver>-opencode-<ver>` | a specific pair of versions (rebuilt if the base image moves) |
| `sha-<commit>` | exactly one commit |

## Use

herdr opens a workspace with a shell pane. Run `opencode` in any pane, or split
panes and run several. Agents (or you) can also spawn them from the CLI:

```bash
herdr pane split --current --direction right    # new shell pane
herdr agent start oc2 --kind opencode --pane <pane_id>
herdr agent list
```

`ctrl+b q` detaches; run `herdr` again to reattach.

## Build locally

```bash
docker build -t sbx-herdr:local .
tests/smoke.sh sbx-herdr:local
docker image save sbx-herdr:local -o sbx-herdr.tar
sbx template load sbx-herdr.tar
sbx run -t sbx-herdr:local opencode
```

## CI and automatic updates

`.github/workflows/image.yml` builds amd64 and arm64 and runs
`tests/smoke.sh` on each push and pull request. On amd64 it starts herdr and
has it spawn an OpenCode agent; on emulated arm64 it checks versions and the
integration only. Pushes to the default branch are published to GHCR.

`.github/workflows/bump.yml` runs daily (and on demand). `scripts/bump.py` checks:

- the base template: newest `docker/sandbox-templates:opencode-X.Y.Z` tag on Docker Hub, pinned by digest
- OpenCode: newest `opencode-ai` release on npm
- herdr: newest herdrdev/herdr GitHub release, with SHA-256 checksums for both architectures

Each takes only releases that have been public for at least **7 days**
(`SOAK_DAYS`), so a bad or compromised upstream release has time to be caught
and pulled first. Prereleases, drafts and deprecated versions are skipped, and
versions never go backwards. When something qualifies, the workflow commits
the bump to `auto/bump`, runs the full build and tests on it, and only if they
pass fast-forwards the default branch and publishes the image.

The release step pushes straight to the default branch with the workflow's
`GITHUB_TOKEN`. If you protect that branch, allow GitHub Actions to push to it,
or the bump will stop before publishing.

To check what a bump would do without changing anything:

```bash
python3 scripts/bump.py --dry-run
```

## Privacy

`.github/workflows/privacy.yml` runs on every push and pull request. It fails
if any commit's author or committer email is not a noreply address, or if
[gitleaks](https://github.com/gitleaks/gitleaks) finds a secret anywhere in the
history. Commit with your GitHub noreply address (`git config user.email
<id>+<user>@users.noreply.github.com`).

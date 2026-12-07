# docker-sandbox-herdr

> [!NOTE]
> This repository is entirely LLM-generated: the code, workflows, tests, docs and commit
> history were written by Claude (Anthropic) via Claude Code, under human direction.

A [Docker Sandboxes](https://docs.docker.com/ai/sandboxes/) (`sbx`) template that runs
[herdr](https://github.com/herdrdev/herdr), a terminal multiplexer for coding agents, with
[OpenCode](https://opencode.ai) ready to launch in its panes.

It is the official OpenCode template (`docker/sandbox-templates:opencode-*`) plus:

- herdr
- herdr's OpenCode integration, so herdr shows each OpenCode pane as `working`,
  `blocked`, `done` or `idle` and can resume its session

Nothing else is added. OpenCode is configured and signed in to a model provider the
same way as in the official template.

## Run it

Requires Docker Desktop with Docker Sandboxes. The image is public on GHCR for
`linux/amd64` and `linux/arm64`.

Create the sandbox once, with the `opencode` agent so sbx sets OpenCode up
(provider credentials and config) as usual:

```bash
sbx create --name herdr \
  --template ghcr.io/pastel0510/docker-sandbox-herdr:latest \
  opencode ~/my-project
```

Then start herdr in it. Run the same command again later to reattach; it also
starts the sandbox if it is stopped:

```bash
sbx exec -it herdr herdr
```

`sbx run --name herdr` also works, but it uses the `opencode` agent's launch
command and opens plain OpenCode rather than herdr. Clean up with
`sbx stop herdr` and `sbx rm herdr`.

| Tag | Meaning |
| --- | --- |
| `latest` | newest published build |
| `herdr-<ver>-opencode-<ver>` | newest build with that pair of versions |
| `sha-<commit>` | the build of one commit |

## Lock down network access

Creating the sandbox with the `opencode` agent applies the built-in OpenCode
kit, and kits add their own network allow rules: every model provider OpenCode
supports, GitHub, npm and opencode.ai. These apply under any sbx network preset,
**including Locked Down** (`deny-all`), because a preset is not an explicit deny
rule. See Docker's
[local policy docs](https://docs.docker.com/ai/governance/local/).

A deny rule takes precedence over every allow rule, the kit's included. To allow
only the destinations you choose, deny the kit's hosts:

```bash
sbx policy deny network "api.anthropic.com,claude.ai,console.anthropic.com,api.business.githubcopilot.com,api.enterprise.githubcopilot.com,api.github.com,api.githubcopilot.com,api.individual.githubcopilot.com,copilot.github.com,github.com,*.githubusercontent.com,raw.githubusercontent.com,codeload.github.com,aiplatform.googleapis.com,generativelanguage.googleapis.com,oauth2.googleapis.com,vertexai.googleapis.com,api.groq.com,api.openai.com,openai.com,auth.openai.com,chatgpt.com,openrouter.ai,api.x.ai,registry.npmjs.org,opencode.ai,*.opencode.ai,deb.debian.org,dhi.io"
```

Before running it, remove from the list every host you want reachable, because
a deny also overrides your own allow rules:

- your model provider, for example `api.anthropic.com` or `api.openai.com`
- `registry.npmjs.org`, if you want `opencode upgrade` to work
- `github.com` and `*.githubusercontent.com`, if you want `herdr update` to work

The command applies to every sandbox. To limit it to one, add
`--sandbox herdr` after `network`; those rules are removed with the sandbox.
Check the result with `sbx policy ls` and
`sbx policy check network <host>`.

The list is the kit's rule set as observed in sbx at the time of writing and may
change between sbx versions; compare it with `sbx policy ls herdr`. With an
enforced Docker organization policy, kit and local allow rules are ignored
entirely and only the organization's allow rules apply.

## Use

herdr opens a workspace with a shell pane. Run `opencode` in any pane, or split
panes and run several. You or an agent can also spawn them from the herdr CLI:

```bash
herdr pane split --current --direction right    # new shell pane
herdr agent start oc2 --kind opencode --pane <pane_id>
herdr agent list
```

`ctrl+b q` detaches; run `herdr` again to reattach. See the
[herdr docs](https://github.com/herdrdev/herdr) for the rest.

## Build locally

```bash
docker build -t sbx-herdr:local .
tests/smoke.sh sbx-herdr:local     # needs docker and python3 on the host
docker image save sbx-herdr:local -o sbx-herdr.tar
sbx template load sbx-herdr.tar
sbx create --name herdr-local -t sbx-herdr:local opencode ~/my-project
sbx exec -it herdr-local herdr
```

## How it stays up to date

`.github/workflows/image.yml` builds amd64 and arm64 and runs `tests/smoke.sh`
on every push and pull request. On amd64 it starts herdr and has it spawn an
OpenCode agent; on emulated arm64 it checks versions and the integration only.
Builds of the default branch are published to GHCR.

`.github/workflows/bump.yml` runs daily. `scripts/bump.py` looks for:

- the base template: newest `docker/sandbox-templates:opencode-X.Y.Z` tag on Docker Hub, pinned by digest
- OpenCode: newest `opencode-ai` release on npm
- herdr: newest herdrdev/herdr GitHub release, with SHA-256 checksums for both architectures

It only takes releases that have been public for at least **7 days**
(`SOAK_DAYS`), so a bad or compromised upstream release has time to be caught
and pulled first. Prereleases, drafts and deprecated versions are skipped, and
versions never go backwards. A qualifying bump is committed to `auto/bump` and
fully built and tested; only if that passes is it fast-forwarded onto the
default branch and published.

To see what a bump would do without changing anything:

```bash
python3 scripts/bump.py --dry-run
```

## Maintaining or forking

- The bump job pushes straight to the default branch with the workflow's
  `GITHUB_TOKEN`. If the branch is protected, allow GitHub Actions to push to it,
  or bumps stop before publishing.
- `.github/workflows/privacy.yml` runs on every push and pull request. It fails if
  a commit's author or committer email is not a noreply address, or if
  [gitleaks](https://github.com/gitleaks/gitleaks) finds a secret anywhere in the
  history. Commit with your GitHub noreply address
  (`git config user.email <id>+<user>@users.noreply.github.com`).

## License

The files in this repository are licensed under the [Apache License 2.0](LICENSE).

The published image also contains third-party software under its own licenses,
which this license does not change:

| Component | License |
| --- | --- |
| [herdr](https://github.com/herdrdev/herdr) | Apache-2.0 |
| [OpenCode](https://github.com/anomalyco/opencode) (`opencode-ai`) | MIT |
| [`docker/sandbox-templates`](https://hub.docker.com/r/docker/sandbox-templates) base image (Ubuntu and bundled tools) | the licenses of its components |

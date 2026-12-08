# Docker Sandboxes (sbx) template: OpenCode + herdr.
#
# sbx keeps the opencode agent's own launch command, so start herdr with
# `sbx exec -it <sandbox> herdr` (see README). CMD ["herdr"] applies to plain
# `docker run`. Inside herdr, run `opencode` in a pane, or let agents spawn
# panes with `herdr agent start --kind opencode`.
#
# The ARGs below are pinned and bumped by .github/workflows/bump.yml
# (scripts/bump.py), which only takes releases that are at least 7 days old.
ARG BASE_IMAGE=docker/sandbox-templates:opencode-0.11.0@sha256:7feb9784bc882dbe014888becb65c23e7fb1d1b24169a68d33660fe44476a0b4
FROM ${BASE_IMAGE}

ARG OPENCODE_VERSION=1.19.6
ARG HERDR_VERSION=0.9.5
ARG HERDR_SHA256_X86_64=14d9e8bc8b4a9e0118d77c32266f76d461f09b40342eb23752960bd89f59929d
ARG HERDR_SHA256_AARCH64=17d7536f2da50859523680ef279dffcac8e4a235f4e46fe8da6c2ec44141897c

USER agent

# The base template ships its own OpenCode; replace it only when the pin differs.
# Installed as agent into the base image's agent-owned npm prefix so in-sandbox
# `opencode upgrade` keeps working. npm pulls every matching platform package
# (~200 MB each); postinstall hard-links the right binary into bin/, so the
# nested node_modules can go.
RUN set -eu; \
    if [ "$(opencode --version)" != "${OPENCODE_VERSION}" ]; then \
      npm install -g "opencode-ai@${OPENCODE_VERSION}"; \
      rm -rf "$(npm root -g)/opencode-ai/node_modules"; \
      npm cache clean --force; \
    fi; \
    test "$(opencode --version)" = "${OPENCODE_VERSION}"

# Install herdr into ~/.local/bin (already on PATH in the base image), the same
# place herdr's own installer uses, so `herdr update` works in the sandbox.
# Then install herdr's OpenCode plugin so herdr gets OpenCode's
# working/blocked/done state and can resume sessions.
RUN set -eu; \
    case "$(uname -m)" in \
      x86_64)  arch=x86_64;  sha="${HERDR_SHA256_X86_64}" ;; \
      aarch64) arch=aarch64; sha="${HERDR_SHA256_AARCH64}" ;; \
      *) echo "unsupported arch: $(uname -m)" >&2; exit 1 ;; \
    esac; \
    mkdir -p "$HOME/.local/bin"; \
    curl -fsSL --retry 3 -o /tmp/herdr \
      "https://github.com/herdrdev/herdr/releases/download/v${HERDR_VERSION}/herdr-linux-${arch}"; \
    echo "${sha}  /tmp/herdr" | sha256sum -c -; \
    install -m 0755 /tmp/herdr "$HOME/.local/bin/herdr"; \
    rm -f /tmp/herdr; \
    herdr --version; \
    herdr integration install opencode

# herdr ships as a bare binary; Apache-2.0 requires passing its license on.
# This repo's LICENSE is the same unmodified Apache-2.0 text herdr uses.
COPY --chown=root:root LICENSE /usr/share/doc/herdr/LICENSE

CMD ["herdr"]

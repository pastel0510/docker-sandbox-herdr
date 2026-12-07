# Docker Sandboxes (sbx) template: OpenCode + herdr.
#
# Starts herdr instead of OpenCode. Inside herdr, open a pane and run
# `opencode`, or let agents spawn panes with `herdr agent start --kind opencode`.
FROM docker/sandbox-templates:opencode

ARG HERDR_VERSION=0.9.5
ARG HERDR_SHA256_X86_64=14d9e8bc8b4a9e0118d77c32266f76d461f09b40342eb23752960bd89f59929d
ARG HERDR_SHA256_AARCH64=17d7536f2da50859523680ef279dffcac8e4a235f4e46fe8da6c2ec44141897c

# Install as agent into ~/.local/bin (already on PATH in the base image), the
# same place herdr's own installer uses, so `herdr update` works in the sandbox.
# Then install herdr's OpenCode plugin so herdr gets OpenCode's
# working/blocked/done state and can resume sessions.
USER agent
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

CMD ["herdr"]

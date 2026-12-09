FROM python:3.13-slim

# Install UV
COPY --from=ghcr.io/astral-sh/uv:latest /uv /uvx /bin/

ENV \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONFAULTHANDLER=1 \
    PYTHONUNBUFFERED=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=on \
    PIP_DEFAULT_TIMEOUT=100 \
    NO_COLOR=true \
    UV_COMPILE_BYTECODE=1 \
    UV_SYSTEM_PYTHON=true \
    UV_PYTHON_DOWNLOADS=never \
    UV_PYTHON_PREFERENCE=only-system \
    UV_PYTHON=3.13 \
    UV_LINK_MODE=copy \
    UV_PROJECT_ENVIRONMENT=/usr/local

# Ports for Jupyter Lab server
EXPOSE 8888

WORKDIR /app

RUN apt-get -y update && \
    apt-get -y install --no-install-recommends libgl1 libglib2.0-0 git build-essential \
        curl ca-certificates ripgrep && \
    rm -rf /var/lib/apt/lists/*

# Install Claude Code (native binary). The installer puts it under /root/.local,
# but the container runs with HOME=/app (bind-mounted), so copy the binary to a
# system-wide location on the PATH.
# Authentication: Claude Code reads CLAUDE_CODE_OAUTH_TOKEN from the environment
# at runtime (docker compose passes it in from .env via env_file). The token is
# deliberately NOT baked into the image.
RUN curl -fsSL https://claude.ai/install.sh | bash && \
    cp -L /root/.local/bin/claude /usr/local/bin/claude && \
    chmod 755 /usr/local/bin/claude && \
    rm -rf /root/.local/bin/claude /root/.local/share/claude /root/.claude /root/.claude.json && \
    claude --version
ENV DISABLE_AUTOUPDATER=1

# Install the project's dependencies using the lockfile and settings
RUN --mount=type=cache,target=/root/.cache/uv \
    --mount=type=bind,source=uv.lock,target=uv.lock \
    --mount=type=bind,source=pyproject.toml,target=pyproject.toml \
    uv sync --frozen --no-install-project

# Install the project
COPY src/agentix/__init__.py src/agentix/
COPY pyproject.toml uv.lock README.md ./
RUN uv sync --frozen

# Link the Docker image automatically to the repository on GitHub
LABEL org.opencontainers.image.source=git@github.com:awerdich/agentix.git

# Copy bash scripts and set executable flags
COPY /bash-scripts/* /run_scripts/
RUN chmod +x /run_scripts/*

# Skip the Claude Code first-run wizard when CLAUDE_CODE_OAUTH_TOKEN is set
ENTRYPOINT ["/run_scripts/claude_init"]

# Run the jupyter server
CMD ["/bin/bash", "/run_scripts/docker_entry"]

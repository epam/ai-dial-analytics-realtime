FROM ubuntu:24.04 AS builder

ENV PYTHONDONTWRITEBYTECODE=1
ENV PYTHONUNBUFFERED=1

WORKDIR /app

RUN apt-get update && \
    apt-get install -y \
        build-essential \
        python3 \
        python3-venv \
        python3-dev \
        pipx

RUN pipx install poetry==2.1.1
ENV POETRY=/root/.local/bin/poetry

RUN python3 -m venv .venv

ENV PATH="/app/.venv/bin:$PATH"

# Install split into two steps (the dependencies and the sources)
# in order to leverage the Docker caching
COPY pyproject.toml poetry.lock poetry.toml README.md ./
RUN ${POETRY} install --no-interaction --no-ansi --no-cache --only main \
    --no-root --no-directory

COPY aidial_analytics_realtime aidial_analytics_realtime
RUN ${POETRY} install --no-interaction --no-ansi --no-cache --only main

# pip is not needed at runtime; its vendored deps (msgpack, urllib3, setuptools) carry CVEs
RUN .venv/bin/python -m pip uninstall -y pip

FROM ubuntu:24.04

# Keeps Python from generating .pyc files in the container
ENV PYTHONDONTWRITEBYTECODE=1

# Turns off buffering for easier container logging
ENV PYTHONUNBUFFERED=1

ENV TOPIC_MODEL="davanstrien/chat_topics"
ENV TOPIC_EMBEDDINGS_MODEL="all-mpnet-base-v2"

# Install ca-certificates is required for https connection to InfluxDB
# zlib1g is upgraded to fix CVE-2026-85091
# libpcre2-8-0 is upgraded to fix CVE-2026-103111, CVE-2026-86145, CVE-2026-89156,
# CVE-2026-89157, CVE-2026-89158, CVE-2026-89160 and CVE-2026-89161
# apt and libapt-pkg6.0t64 are upgraded to fix CVE-2026-109518
# perl-base is upgraded to fix CVE-2026-82560
# libc6 and libc-bin are upgraded to fix CVE-2026-18374, CVE-2026-84243, CVE-2026-8674,
# CVE-2026-86805, CVE-2026-95818 and CVE-2026-97399
# libexpat1 is upgraded to fix CVE-2026-137992, CVE-2026-134703, CVE-2026-128241, CVE-2026-124317,
# CVE-2026-117610, CVE-2026-118370, CVE-2026-115506, CVE-2026-113351, CVE-2026-77214,
# CVE-2026-102633, CVE-2026-93990 and USN-9276-1
# libsqlite3-0 is upgraded to fix CVE-2026-119371, CVE-2026-119373, CVE-2026-119374 and CVE-2026-119375
# python3.12 packages are upgraded to fix CVE-2026-115557, CVE-2026-19445, CVE-2026-19553,
# CVE-2026-82049, CVE-2026-11940, CVE-2026-11972, CVE-2026-7210 and USN-9293-1
RUN apt-get update && \
    apt-get install -y python3 ca-certificates zlib1g libpcre2-8-0 apt libapt-pkg6.0t64 perl-base libc6 libc-bin \
        libexpat1 libsqlite3-0 python3.12 python3.12-minimal libpython3.12-minimal libpython3.12-stdlib

WORKDIR /app

# Create a non-root user with an explicit UID
RUN useradd -m -u 1001 -s /bin/bash appuser
COPY --chown=appuser --from=builder /app .

COPY ./scripts/docker_entrypoint.sh /docker_entrypoint.sh
RUN chmod +x /docker_entrypoint.sh

ENV PATH="/app/.venv/bin:$PATH"

USER appuser

EXPOSE 5000

HEALTHCHECK  --interval=10s --timeout=5s --start-period=30s --retries=6 \
    CMD wget --no-verbose --tries=1 --spider http://localhost:5000/health || exit 1

ENTRYPOINT ["/docker_entrypoint.sh"]

# syntax=docker/dockerfile:1
FROM python:3.12.16-slim-bookworm@sha256:44cf1793efa7c7a476bb0f2cff81443f4a072c90c1cb127e2924933daa3e8c64 AS base
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
RUN apt-get update && apt-get install -y --no-install-recommends ffmpeg ca-certificates libgomp1 \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --uid 10001 --create-home radio \
    && install -d -o radio -g radio /data /home/radio/.cache
WORKDIR /app/tools/radio/studio

FROM base AS web
COPY tools/radio/studio/requirements.txt /tmp/requirements.txt
RUN python -m pip install --no-cache-dir --no-deps -r /tmp/requirements.txt
COPY tools/radio/gestionar.py /app/tools/radio/
COPY tools/radio/studio/library.py tools/radio/studio/media.py tools/radio/studio/store.py tools/radio/studio/publishing.py tools/radio/studio/webapp.py ./
COPY tools/radio/studio/web/ web/
USER radio
EXPOSE 8080
CMD ["gunicorn", "--workers", "2", "--threads", "2", "--timeout", "150", "--bind", "0.0.0.0:8080", "webapp:create_app()"]

FROM base AS worker
ENV HF_HUB_DISABLE_TELEMETRY=1 HF_HUB_DISABLE_IMPLICIT_TOKEN=1 NLTK_DATA=/usr/share/nltk_data
ARG TARGETARCH
COPY tools/radio/studio/model-requirements.lock tools/radio/studio/model-arm64.lock /tmp/
RUN case "$TARGETARCH" in \
      amd64) python -m pip install --no-cache-dir --require-hashes -r /tmp/model-requirements.lock ;; \
      arm64) apt-get update \
        && apt-get install -y --no-install-recommends build-essential pkg-config libopus-dev \
        && CMAKE_POLICY_VERSION_MINIMUM=3.5 python -m pip install --no-cache-dir --no-deps -r /tmp/model-arm64.lock \
        && apt-get purge -y --auto-remove build-essential pkg-config libopus-dev \
        && rm -rf /var/lib/apt/lists/* ;; \
      *) exit 1 ;; \
    esac
ADD --checksum=sha256:ccb98dbd28430408737a985632b775b53637f25c1a6c2e421c93763d19cda4e2 \
    https://codeload.github.com/GeiserX/Sanitune/tar.gz/238ac22e0916e364767514f6d366f2bceea2e9a3 /tmp/sanitune.tar.gz
ADD --checksum=sha256:e57f64187974277726a3417ca6f181ec5403676c717672eef6a748a7b20e0106 \
    https://raw.githubusercontent.com/nltk/nltk_data/550b6625bcef1f2abff2ff770a5a0d272c9c6b2a/packages/tokenizers/punkt_tab.zip /tmp/punkt_tab.zip
RUN python -m zipfile -e /tmp/punkt_tab.zip /usr/share/nltk_data/tokenizers \
    && rm /tmp/punkt_tab.zip \
    && python -m pip install --no-cache-dir --no-build-isolation --no-deps /tmp/sanitune.tar.gz \
    && tar -xOzf /tmp/sanitune.tar.gz --wildcards '*/LICENSE' > /home/radio/Sanitune-LICENSE \
    && rm /tmp/sanitune.tar.gz
COPY tools/radio/gestionar.py /app/tools/radio/
COPY tools/radio/studio/engine.py tools/radio/studio/library.py tools/radio/studio/media.py tools/radio/studio/store.py tools/radio/studio/worker.py ./
USER radio
CMD ["python", "worker.py"]

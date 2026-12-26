# acidchess - Developed by acidvegas in Python (https://github.com/acidvegas)
# Dockerfile

# Build Fairy-Stockfish for the computer opponent
# Same Alpine release as the Python image below, so the engine runs on the C++ runtime it was built with
FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS engine
ARG FSF_COMMIT=9f778da667f6e07dae1e85d3e2ea204fc6dee94d
ARG ARCH=x86-64-modern
RUN apk add --no-cache git make g++
RUN git clone https://github.com/fairy-stockfish/Fairy-Stockfish.git /fsf && cd /fsf && git checkout $FSF_COMMIT
RUN cd /fsf/src && make -j$(nproc) build ARCH=$ARCH largeboards=yes all=yes && strip stockfish

FROM python:3.12-alpine@sha256:3ed2b2d6f92e4b4fce1ae0ea0e6759f05799626387ec288962e947565ab7d3dc

WORKDIR /app

COPY requirements.txt .

# zope.interface (a gevent dependency) has no musl wheel, so build its pure-python version
RUN PURE_PYTHON=1 python3 -m pip install --no-cache-dir --only-binary :all: --no-binary zope.interface -r requirements.txt && rm requirements.txt

# The engine is C++, so it needs the C++ runtime
RUN apk add --no-cache libstdc++

COPY --from=engine /fsf/src/stockfish /engines/fairy-stockfish
COPY acidchess/ .

ENV ACIDCHESS_DATA_DIR=/data
ENV ACIDCHESS_ENGINE=/engines/fairy-stockfish
ENV PYTHONUNBUFFERED=1
# Run as an unprivileged user that owns only the data directory
RUN adduser -D -u 10102 app && mkdir -p /data && chown app:app /data

EXPOSE 20001

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s CMD wget -qO- http://127.0.0.1:20001/healthz || exit 1

USER app

# Room state lives in process memory, so run a single gevent worker
CMD ["gunicorn", "--worker-class", "gevent", "--workers", "1", "--worker-connections", "1000", "--graceful-timeout", "5", "--bind", "0.0.0.0:20001", "app:app"]

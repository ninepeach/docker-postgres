FROM debian:13-slim

ENV PG_MAJOR=17

# Install dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
        wget curl ca-certificates gnupg gpg lsb-release tzdata locales gosu \
        && rm -rf /var/lib/apt/lists/*

# Add PostgreSQL APT repo
RUN echo "deb [signed-by=/usr/share/keyrings/postgresql.gpg] http://apt.postgresql.org/pub/repos/apt trixie-pgdg main" \
        > /etc/apt/sources.list.d/pgdg.list \
    && curl -fsSL https://www.postgresql.org/media/keys/ACCC4CF8.asc \
        | gpg --dearmor -o /usr/share/keyrings/postgresql.gpg

# Add TimescaleDB repo
RUN echo "deb [signed-by=/usr/share/keyrings/timescaledb.gpg] https://packagecloud.io/timescale/timescaledb/debian/ trixie main" \
        > /etc/apt/sources.list.d/timescaledb.list \
    && curl -fsSL https://packagecloud.io/timescale/timescaledb/gpgkey \
        | gpg --dearmor -o /usr/share/keyrings/timescaledb.gpg

# Install PostgreSQL + TimescaleDB
RUN apt-get update && apt-get install -y --no-install-recommends \
        postgresql-17 postgresql-contrib-17 timescaledb-2-postgresql-17 \
        && rm -rf /var/lib/apt/lists/*

# ----------------------------------------------------
# Force recreate postgres user/group with custom UID/GID
# ----------------------------------------------------
ARG POSTGRES_UID=1112
ARG POSTGRES_GID=1112

# Remove existing postgres user/group if they already exist
RUN if getent passwd postgres >/dev/null 2>&1; then \
        userdel -r postgres || true; \
    fi && \
    if getent group postgres >/dev/null 2>&1; then \
        groupdel postgres || true; \
    fi

# Recreate postgres group
RUN groupadd -g $POSTGRES_GID postgres

# Recreate postgres user
RUN useradd -u $POSTGRES_UID -g $POSTGRES_GID -m -s /bin/bash postgres

RUN mkdir -p /var/run/postgresql && \
    chown -R $POSTGRES_UID:$POSTGRES_GID /var/run/postgresql

ENV PGDATA=/var/lib/postgresql/data
ENV PATH="/usr/lib/postgresql/$PG_MAJOR/bin:${PATH}"

# Copy config template
COPY config /config

# Copy entrypoint
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

VOLUME ["/var/lib/postgresql/data"]

EXPOSE 5432

ENTRYPOINT ["entrypoint.sh"]
CMD ["postgres"]
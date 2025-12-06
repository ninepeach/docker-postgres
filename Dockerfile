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
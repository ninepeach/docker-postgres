#!/usr/bin/env bash
set -e

###############################################
# Environment Defaults
###############################################
: "${PGDATA:=/var/lib/postgresql/data}"
: "${POSTGRES_USER:=postgres}"
: "${POSTGRES_PASSWORD:=postgres}"
: "${POSTGRES_DB:=postgres}"

: "${CLUSTER_NAME:=pg17-node}"
: "${SHARED_BUFFERS:=1GB}"
: "${EFFECTIVE_CACHE_SIZE:=3GB}"
: "${MAX_CONNECTIONS:=100}"
: "${WAL_KEEP_SIZE:=1GB}"

# Replication
: "${ROLE:=primary}"                   # primary | replica
: "${PRIMARY_HOST:=}"
: "${PRIMARY_PORT:=5432}"
: "${REPLICATOR_USER:=replicator}"
: "${REPLICATOR_PASSWORD:=replicatorpass}"

###############################################
# Drop root privileges and fix permission
###############################################
if [ "$(id -u)" = "0" ]; then
    mkdir -p "$PGDATA"
    chmod 700 "$PGDATA"
    chown -R postgres:postgres /var/lib/postgresql
    exec gosu postgres "$0" "$@"
fi


###############################################
# Render postgresql.conf from template
###############################################
render_postgresql_conf() {
    echo "Rendering postgresql.conf..."

    sed \
      -e "s#{{MAX_CONNECTIONS}}#${MAX_CONNECTIONS}#g" \
      -e "s#{{SHARED_BUFFERS}}#${SHARED_BUFFERS}#g" \
      -e "s#{{EFFECTIVE_CACHE_SIZE}}#${EFFECTIVE_CACHE_SIZE}#g" \
      -e "s#{{WAL_KEEP_SIZE}}#${WAL_KEEP_SIZE}#g" \
      -e "s#{{CLUSTER_NAME}}#${CLUSTER_NAME}#g" \
      /config/postgresql.conf.template \
      > "$PGDATA/postgresql.conf"

    mkdir -p "$PGDATA/conf.d"
}


###############################################
# Render pg_hba.conf
###############################################
render_pg_hba_conf() {
    echo "Rendering pg_hba.conf..."

    cat > "$PGDATA/pg_hba.conf" <<EOF
# Allow local connections
local   all             all                                     trust

# Allow replication from any IP in Docker network
host    replication     ${REPLICATOR_USER}     0.0.0.0/0       scram-sha-256

# Allow all normal connections
host    all             all                    0.0.0.0/0       scram-sha-256
EOF
}


###############################################
# PRIMARY initialization
###############################################
init_primary() {
    echo "Initializing PRIMARY node..."

    initdb -D "$PGDATA" --encoding=UTF8 --locale=C

    render_postgresql_conf
    render_pg_hba_conf

    echo "Starting temporary PostgreSQL..."
    postgres -D "$PGDATA" &
    local pid=$!

    until pg_isready -q; do
        echo "Waiting for PostgreSQL..."
        sleep 1
    done

    echo "Ensuring postgres superuser exists..."
    psql -v ON_ERROR_STOP=1 -d postgres <<EOSQL
DO \$\$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '${POSTGRES_USER}') THEN
        CREATE ROLE "${POSTGRES_USER}" WITH SUPERUSER LOGIN PASSWORD '${POSTGRES_PASSWORD}';
    ELSE
        ALTER ROLE "${POSTGRES_USER}" WITH SUPERUSER LOGIN PASSWORD '${POSTGRES_PASSWORD}';
    END IF;
END
\$\$;
EOSQL

    echo "Creating database ${POSTGRES_DB}..."
    psql -v ON_ERROR_STOP=1 -d postgres \
        -c "CREATE DATABASE \"${POSTGRES_DB}\" OWNER \"${POSTGRES_USER}\";" \
        || true

    echo "Ensuring replication user exists..."
    psql -v ON_ERROR_STOP=1 -d postgres <<EOSQL
DO \$\$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '${REPLICATOR_USER}') THEN
        CREATE ROLE "${REPLICATOR_USER}" WITH REPLICATION LOGIN PASSWORD '${REPLICATOR_PASSWORD}';
    END IF;
END
\$\$;
EOSQL

    echo "Stopping temporary PostgreSQL..."
    pg_ctl -D "$PGDATA" -m fast stop
    wait "$pid" || true

    echo "PRIMARY initialization complete."
}


###############################################
# REPLICA initialization
###############################################
init_replica() {
    echo "Initializing REPLICA node..."

    if [ -z "$PRIMARY_HOST" ]; then
        echo "ERROR: PRIMARY_HOST must be provided"
        exit 1
    fi

    rm -rf "$PGDATA"/*
    mkdir -p "$PGDATA"

    echo "Waiting for PRIMARY $PRIMARY_HOST:$PRIMARY_PORT to be ready..."
    until pg_isready -h "$PRIMARY_HOST" -p "$PRIMARY_PORT" -U "$REPLICATOR_USER"; do
        echo "$PRIMARY_HOST:$PRIMARY_PORT - not ready yet"
        sleep 2
    done
    echo "Primary is ready."

    echo "Running pg_basebackup..."
    PGPASSWORD="$REPLICATOR_PASSWORD" pg_basebackup \
        -h "$PRIMARY_HOST" \
        -p "$PRIMARY_PORT" \
        -U "$REPLICATOR_USER" \
        -D "$PGDATA" \
        -Fp -Xs -P -R

    chmod 700 "$PGDATA"

    echo "Replica initialization complete."
}


###############################################
# MAIN EXECUTION
###############################################
if [ ! -s "$PGDATA/PG_VERSION" ]; then
    if [ "$ROLE" = "replica" ]; then
        init_replica
    else
        init_primary
    fi
fi

echo "Starting PostgreSQL as ROLE=$ROLE..."
exec postgres -D "$PGDATA"
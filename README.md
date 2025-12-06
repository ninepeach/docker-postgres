# docker-postgres

A reproducible PostgreSQL Docker image with:

- Fixed OS version (Alpine 3.20)
- Fixed PostgreSQL version (17.2)
- Zero glibc/locale issues
- Optional custom configuration (postgresql.conf)
- Auto-run init scripts (SQL + Shell)

## Example


```bash

docker pull ninepeach/docker-postgres:latest

sudo adduser --uid 1112 docker-postgres
mkdir -p /data/pg17-primary
chown -R 1112:1112 /data/pg17-primary

docker run -d \
  --name pg17-primary \
  -e ROLE=primary \
  -e POSTGRES_USER=user1 \
  -e POSTGRES_PASSWORD='yourpass' \
  -e POSTGRES_DB=stone \
  -e SHARED_BUFFERS=2GB \
  -v /data/pg17-primary:/var/lib/postgresql/data \
  -p 5432:5432 \
  ninepeach/docker-postgres:latest


sudo adduser --uid 1112 docker-postgres
mkdir -p /data/pg17-replica1
chown -R 1112:1112 /data/pg17-replica1

  docker run -d \
  --name pg17-replica1 \
  -e ROLE=replica \
  -e PRIMARY_HOST=192.168.x.x \
  -e PRIMARY_PORT=5432 \
  -e REPLICATOR_USER=replicator \
  -e REPLICATOR_PASSWORD=yourpass \
  -e SHARED_BUFFERS=2GB \
  -v /data/pg-replica1:/var/lib/postgresql/data \
  -p 5433:5432 \
  ninepeach/docker-postgres:latest

```

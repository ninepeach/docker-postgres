docker buildx build \
  --platform linux/amd64,linux/arm64 \
  -t ninepeach/docker-postgres:latest \
  -t ninepeach/docker-postgres:17 \
  --push .

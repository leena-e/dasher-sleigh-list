#!/bin/sh
# Runs once when the container starts (nginx runs every script in
# /docker-entrypoint.d/). It writes a tiny JSON file describing THIS
# container, so the web page can show which copy of the app answered.
ELF="$(hostname)"
ZONE="unknown"
RUNTIME="Docker"

# On ECS, a metadata endpoint tells the container where it is running.
if [ -n "$ECS_CONTAINER_METADATA_URI_V4" ]; then
  META="$(wget -q -T 2 -O - "$ECS_CONTAINER_METADATA_URI_V4/task" 2>/dev/null || true)"
  ZONE="$(echo "$META" | sed -n 's/.*"AvailabilityZone":"\([^"]*\)".*/\1/p')"
  TASK="$(echo "$META" | sed -n 's/.*"TaskARN":"[^"]*\/\([^"\/]*\)".*/\1/p')"
  [ -n "$TASK" ] && ELF="$(echo "$TASK" | cut -c1-8)"
  [ -z "$ZONE" ] && ZONE="unknown"
  RUNTIME="ECS Fargate"
fi

# On Kubernetes, this variable is always set inside a pod.
if [ -n "$KUBERNETES_SERVICE_HOST" ]; then
  RUNTIME="Kubernetes"
  [ -n "$NODE_ZONE" ] && ZONE="$NODE_ZONE"
fi

printf '{"elf":"%s","zone":"%s","runtime":"%s","started":"%s"}\n' \
  "$ELF" "$ZONE" "$RUNTIME" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  > /usr/share/nginx/html/elf.json
echo "40-elf.sh: this container is elf $ELF ($RUNTIME, zone $ZONE)"

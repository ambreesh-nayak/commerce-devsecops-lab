#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${KUBE_CONTEXT:?Set an explicitly approved context}"
: "${NAMESPACE:?Set the target namespace}"
: "${VALUES_FILE:?Set a values file with cloud DB and ingress configuration}"
: "${VERIFY_URL:?Set the internal HTTPS base URL or localhost port-forward URL}"
: "${WEB_IMAGE:?Set the scanned immutable web image reference}"
: "${GATEWAY_IMAGE:?Set the scanned immutable gateway image reference}"
: "${API_IMAGE:?Set the scanned immutable API image reference}"

case "$VERIFY_URL" in https://*|http://localhost:*|http://127.0.0.1:*) ;; *) echo 'Verify URL must use HTTPS or localhost' >&2; exit 2;; esac
for image in "$WEB_IMAGE" "$GATEWAY_IMAGE" "$API_IMAGE"; do
  [[ "$image" =~ @sha256:[0-9a-f]{64}$ ]] || { echo 'Use scanned image digests, not tags.' >&2; exit 2; }
done
release="${RELEASE_NAME:-atlas-market}"
args=(--kube-context "$KUBE_CONTEXT" --namespace "$NAMESPACE")
[[ "$release" =~ ^[a-z][a-z0-9-]{0,51}$ ]] || { echo 'Invalid Helm release name.' >&2; exit 2; }
inventory=$(helm list "${args[@]}" --all --filter "^$release$" -o json)
previous=$(printf '%s' "$inventory" | python3 -c '
import json,sys
rows=json.load(sys.stdin)
if rows and not any(r["status"] == "deployed" for r in rows):
    sys.exit("Release exists but has no healthy deployed revision; stop and inspect Helm history.")
print(next((r["revision"] for r in rows if r["status"] == "deployed"), ""))')

helm upgrade --install "$release" deploy/chart "${args[@]}" \
  -f "$VALUES_FILE" \
  --set-string web.image="$WEB_IMAGE" \
  --set-string gateway.image="$GATEWAY_IMAGE" \
  --set-string api.image="$API_IMAGE" \
  --atomic --cleanup-on-fail --wait --timeout 25m --history-max 12

if curl --silent --show-error --fail --retry 5 --retry-all-errors --retry-delay 3 --max-time 10 "$VERIFY_URL/readyz" >/dev/null \
  && catalog=$(curl --silent --show-error --fail --max-time 10 "$VERIFY_URL/api/catalog") \
  && python3 -c '
import json,sys
try:
    data=json.load(sys.stdin)
except (ValueError, UnicodeError):
    sys.exit("Catalog did not return valid JSON.")
if not isinstance(data,list) or not data or any(not isinstance(p,dict) or "id" not in p or "name" not in p for p in data):
    sys.exit("Catalog response did not match the expected schema.")
' <<< "$catalog"; then
  echo 'Rolling release passed readiness and read-only catalog verification.'
else
  if [[ -n "$previous" ]]; then
    echo 'Post-release verification failed; restoring the previous Helm revision.' >&2
    helm rollback "$release" "$previous" "${args[@]}" --wait --cleanup-on-fail --timeout 25m
    curl --silent --show-error --fail --retry 3 --retry-all-errors --retry-delay 3 --max-time 10 "$VERIFY_URL/readyz" >/dev/null
    echo "Rollback to revision $previous passed readiness." >&2
  else
    echo 'No previous release exists; no automatic rollback is possible.' >&2
  fi
  exit 4
fi

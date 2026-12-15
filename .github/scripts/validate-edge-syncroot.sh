#!/usr/bin/env bash
set -euo pipefail

render_kustomize() {
  local path="$1"
  if command -v kustomize >/dev/null 2>&1; then
    kustomize build "$path"
    return
  fi
  if command -v kubectl >/dev/null 2>&1; then
    kubectl kustomize "$path"
    return
  fi
  echo "::error::Neither 'kustomize' nor 'kubectl' found in runner PATH."
  exit 1
}

# flux/edge-syncroot/base uses placeholder hostnames and names, so every overlay must
# replace them. Assert on the rendered output: a patch aimed at the wrong
# resource name parses fine but never applies.
for dir in ./flux/edge-syncroot/*/; do
  env=$(basename "$dir")
  [ "$env" = base ] && continue

  rendered=$(render_kustomize "$dir")
  if grep -qE 'placeholder[.-]invalid' <<<"$rendered"; then
    echo "::error::${dir} leaves base placeholders unpatched"
    exit 1
  fi
done

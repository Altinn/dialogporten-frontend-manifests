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

# flux/syncroot/base pins spec.path of every Flux Kustomization to one
# environment, so every overlay must patch them. An overlay that forgets
# would publish a syncroot that deploys the base environment's manifests
# instead of its own. Assert on the rendered paths, per Kustomization:
# a patch aimed at the wrong resource name parses fine but never
# applies, leaving the base's hardcoded spec.path in place.
rendered_path() {
  # Prints spec.path of the named Flux Kustomization in a kustomize render.
  awk -v want="$1" '
    /^---/ { kind = ""; name = "" }
    /^kind: / { kind = $2 }
    kind == "Kustomization" && /^  name: / { name = $2 }
    kind == "Kustomization" && name == want && /^  path: / { print $2 }
  '
}

for dir in ./manifests/environments/*/; do
  env=$(basename "$dir")
  overlay="./flux/syncroot/${env}/kustomization.yaml"

  if [ ! -f "$overlay" ]; then
    echo "::error::Missing ${overlay}"
    exit 1
  fi

  rendered=$(render_kustomize "./flux/syncroot/${env}")
  for pair in "arbeidsflate-migration=./environments/${env}/migration" "arbeidsflate-apps=./environments/${env}" "arbeidsflate-frontend=./environments/${env}/frontend"; do
    name="${pair%%=*}"
    expected="${pair#*=}"
    selected=$(printf '%s\n' "$rendered" | rendered_path "$name")
    if [ "$selected" != "$expected" ]; then
      echo "::error::./flux/syncroot/${env}/ gives ${name} the path '${selected:-<none>}' but must give it ${expected}"
      exit 1
    fi
  done
done

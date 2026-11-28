#!/usr/bin/env bash
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
repository="$(cd "$root/../../.." && pwd)"
for tool in terraform helm kubeconform; do
  command -v "$tool" > /dev/null || { printf 'Error: %s is required.\n' "$tool" >&2; exit 1; }
done

terraform fmt -check -recursive "$root" "$repository/bootstrap/aws-prod"
for script in "$root"/scripts/*.sh; do bash -n "$script"; done
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
target="$tmp/environments/aws/prod"
mkdir -p "$target" "$tmp/shared"
cp -R "$repository/shared/." "$tmp/shared/"
for asset in argocd functions load-balancer-controller policies; do
  cp -R "$root/$asset" "$target/"
done
for stage in bootstrap/aws-prod environments/aws/prod/{foundation,platform,edge}; do
  mkdir -p "$tmp/$stage"
  cp "$repository/$stage"/*.tf "$repository/$stage/.terraform.lock.hcl" "$tmp/$stage/"
  terraform -chdir="$tmp/$stage" init -backend=false -input=false -lockfile=readonly
  terraform -chdir="$tmp/$stage" validate
done

helm template aws-load-balancer-controller aws-load-balancer-controller \
  --repo https://aws.github.io/eks-charts --version "$(cat "$root/load-balancer-controller/chart-version.txt")" \
  --namespace kube-system --values "$root/load-balancer-controller/values.yaml" \
  --set clusterName=deployment-project-prod > "$tmp/controller.yaml"
kubeconform -strict -summary -schema-location default \
  -schema-location "$repository/shared/gateway-schemas/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json" "$tmp/controller.yaml"
printf 'Production configuration checks passed.\n'

#!/usr/bin/env bash
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
stage="${1:-}"
case "$stage" in
  foundation|platform|edge) shift ;;
  *) printf 'Error: select foundation, platform or edge.\n' >&2; exit 1 ;;
esac

account_file="$root/config/account-id"
[[ -f "$account_file" ]] || { printf 'Error: prepare config/account-id; see the production README.\n' >&2; exit 1; }
account="$(cat "$account_file")"
[[ "$account" =~ ^[0-9]{12}$ && "$account" != 245361883993 ]] || {
  printf 'Error: select a dedicated production AWS account.\n' >&2
  exit 1
}
export TF_VAR_production_account_id="$account"
"$root/scripts/check-stage.sh" "$stage" "$@"

stage_root="$root/$stage"
options=(-input=false -lock-timeout=5m)
if [[ "$stage" == foundation || "$stage" == edge ]]; then
  config="$root/config/operator.tfvars"
  [[ -f "$config" ]] || { printf 'Error: prepare config/operator.tfvars.\n' >&2; exit 1; }
  options+=("-var-file=$config")
fi

umask 077
backend="$(mktemp)"
trap 'rm -f -- "$backend"' EXIT
bucket="deployment-project-prod-tfstate-$account-eu-north-1"
printf 'bucket = "%s"\nallowed_account_ids = ["%s"]\n' "$bucket" "$account" > "$backend"
printf 'Production AWS account: %s; backend: %s; cluster: deployment-project-prod\n' "$account" "$bucket"
terraform -chdir="$stage_root" init -input=false -lockfile=readonly -backend-config="$backend"
terraform -chdir="$stage_root" plan "${options[@]}" -out=stage.tfplan
terraform -chdir="$stage_root" show stage.tfplan
printf 'Review the saved plan, then apply with: terraform -chdir=%q apply stage.tfplan\n' "$stage_root"

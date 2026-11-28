# AWS production infrastructure

Production has its own AWS account, `aws-project-prod` profile, EKS cluster
`deployment-project-prod`, private Multi-AZ RDS, and state bucket. It uses the
same pinned infrastructure dependencies as staging. The two application replicas
prefer separate availability zones, and the VPC has a NAT gateway in each zone.
The internet-facing CloudFront distribution is restricted to approved operator IPs
and serves a private internal ALB. These resources incur ongoing AWS charges.

Run the commands below from the `infra` repository. Configure `aws-project-prod`
for the production account in `eu-north-1`, verify it with
`aws sts get-caller-identity --profile aws-project-prod`, and save its 12-digit
ID in the ignored `environments/aws/prod/config/account-id`. The production
planner rejects the staging account. Copy and fill the ignored operator allowlist:

```sh
cp -n environments/aws/prod/config/operator.tfvars.example \
  environments/aws/prod/config/operator.tfvars
chmod 600 environments/aws/prod/config/{account-id,operator.tfvars}
```

## Prepare the state backend

The production bucket is named
`deployment-project-prod-tfstate-<account-id>-eu-north-1`. After a teardown,
check which resources, state and database backups remain in the production
account. If the bucket survived, verify its ownership and inspect the
`bootstrap/terraform.tfstate`, `prod/terraform.tfstate`,
`prod/platform/terraform.tfstate` and `prod/edge/terraform.tfstate` keys.
Reuse the authoritative production backend. If resources remain and their state
is missing, follow [state recovery](../../../docs/state.md#recover-state-before-applying)
before running new plans. Access errors leave the bucket or key status unknown.

If you verify the bucket is absent and resolve any missing state, create it using
the versioned, encrypted, public-access-blocked configuration in
`bootstrap/aws-prod`. For bucket creation, use a private directory outside Git
containing `main.tf`, `state.tf`, and `.terraform.lock.hcl` from that root.
Omit `backend.tf` initially so Terraform can use local state while creating
the bucket. Set `TF_VAR_production_account_id` to the verified account ID and
review the saved bootstrap plan before applying it.

After the bucket exists, add the committed `backend.tf` and provide a private
HCL file containing `bucket` and `allowed_account_ids`:

```sh
account=$(cat environments/aws/prod/config/account-id)
# Set BOOTSTRAP_DIR to the private directory used for the initial apply.
(
  umask 077
  printf 'bucket = "deployment-project-prod-tfstate-%s-eu-north-1"\nallowed_account_ids = ["%s"]\n' \
    "$account" "$account" > "$BOOTSTRAP_DIR/backend.local.hcl"
)
terraform -chdir="$BOOTSTRAP_DIR" init -migrate-state \
  -backend-config=backend.local.hcl
terraform -chdir="$BOOTSTRAP_DIR" state list
```

Verify the state owns the bucket in the production account. Retain the private
state recovery record as described in [state and recovery](../../../docs/state.md).
The foundation, platform and edge use separate keys under `prod/`.

## Plan and verify each stage

```sh
./scripts/validate.sh --environment aws/prod
./scripts/plan.sh --environment aws/prod --stage foundation
# Review stage.tfplan before an explicit terraform apply.
```

After foundation, configure the production Kubernetes context and plan platform:

```sh
PROD_CONTEXT=aws-deployment-project-prod
aws eks update-kubeconfig --name deployment-project-prod --profile aws-project-prod \
  --region eu-north-1 --alias "$PROD_CONTEXT"
./scripts/plan.sh --environment aws/prod --stage platform --context "$PROD_CONTEXT"
```

After applying the reviewed platform plan, follow the
[GitOps production runbook](https://github.com/pquarg/gitops/blob/main/docs/production/setup.md).
Wait for the internal `prod-demo-api` ALB and healthy targets. Then plan edge:

```sh
./scripts/plan.sh --environment aws/prod --stage edge --context "$PROD_CONTEXT"
```

Review and apply edge, then read the CloudFront HTTPS URL from
`terraform -chdir=environments/aws/prod/edge output myfastapiapp_https`.
Verify HTTPS and workload readiness and record the production release revision.
Restore database snapshots into a separate instance and verify them before
changing the app's connection Secret. The staging teardown helpers are scoped
to staging resources.

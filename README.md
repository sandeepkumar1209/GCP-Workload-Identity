# GCP Keyless Authentication with GitHub Actions and Terraform

This repository demonstrates keyless authentication from **GitHub Actions** to **Google Cloud Platform (GCP)** using **OpenID Connect (OIDC)** and **Workload Identity Federation (WIF)**. It then uses Terraform to create a Compute Engine virtual machine and stores Terraform state in a Google Cloud Storage (GCS) bucket.

No GCP service-account JSON key is stored in this repository or in GitHub Actions secrets.

## Architecture

1. GitHub Actions requests an OIDC token. The workflow sets `id-token: write`.
2. `google-github-actions/auth@v3` exchanges the GitHub OIDC token with Google Cloud STS.
3. Google verifies the token against the GitHub Actions issuer and evaluates the configured WIF attribute condition.
4. STS issues short-lived credentials that impersonate the configured GCP service account.
5. Terraform uses those credentials to initialize the GCS backend and manage the VM.

## Repository Structure

```text
.
├── .github/
│   └── workflows/
│       └── deploy-vm.yml    # Manual plan, apply, and destroy workflow
├── vm.tf                    # GCS backend and Compute Engine resources
└── README.md
```

## Resources Created

| Resource | Terraform name | Value |
| --- | --- | --- |
| GCS state backend | `backend "gcs"` | Bucket supplied with `terraform init`; state prefix is `terraform/state` |
| Compute Engine VM | `google_compute_instance.default` | `wif-test-vm` |
| Machine type | VM property | `e2-medium` |
| Operating system | Boot disk image | `debian-cloud/debian-11` |
| Region | `var.region` | `asia-south1` |
| Zone | `var.zone` | `asia-south1-a` |
| Network | VM network | Existing `default` VPC network |
| External IP | `access_config` | Ephemeral address |

The external IP is exported as the `instance_ip` Terraform output.

## CI/CD Workflow

The workflow in `.github/workflows/deploy-vm.yml` is triggered manually with **Run workflow**. It supports:

- `plan`: Initialize and validate Terraform, then show a proposed change.
- `apply`: Initialize, validate, plan, and apply the saved plan.
- `destroy`: Remove resources tracked by the Terraform state.

The workflow performs these steps:

1. Requests a GitHub OIDC token by granting `id-token: write`.
2. Authenticates to GCP with `google-github-actions/auth@v3`.
3. Installs Terraform `1.9.8`.
4. Initializes the GCS backend using `TF_BACKEND_BUCKET`.
5. Runs `terraform validate`.
6. Runs the selected Terraform plan, apply, or destroy action.

The workflow does not currently run automatically on push or pull request events.

## Prerequisites

Before running the workflow, configure the following:

- A GCP project with billing enabled.
- Compute Engine and IAM APIs enabled.
- An existing GCS bucket for Terraform state.
- A GitHub Workload Identity Pool.
- An OIDC Workload Identity Provider for `https://token.actions.githubusercontent.com`.
- A GCP service account for Terraform to impersonate.
- An IAM binding on the service account for `roles/iam.workloadIdentityUser`.
- Service-account permissions to read/write Terraform state and manage Compute Engine instances.

Use organization-approved, least-privilege IAM roles rather than broad project roles whenever possible.

## Configuration

The workflow currently defines these values in its `env` block:

| Variable | Purpose |
| --- | --- |
| `GCP_PROJECT_ID` | GCP project used by the workflow |
| `TF_BACKEND_BUCKET` | GCS bucket used for Terraform state |
| `TF_VAR_gcp_project_id` | Terraform `gcp_project_id` input |
| `WIF_PROVIDER` | Full Workload Identity Provider resource name |
| `GCP_SA_EMAIL` | Service account that Terraform impersonates |

Update these values for your GCP project before running the workflow. The GCS bucket must already exist and must follow GCS naming rules.

The VM inputs are declared in `vm.tf`:

| Variable | Default | Description |
| --- | --- | --- |
| `gcp_project_id` | No default | Target GCP project |
| `region` | `asia-south1` | GCP region |
| `zone` | `asia-south1-a` | Zone for the VM |
| `vm_name` | `wif-test-vm` | Compute Engine instance name |

Set `TF_VAR_gcp_project_id` as shown in the workflow. Add `TF_VAR_region`, `TF_VAR_zone`, or `TF_VAR_vm_name` to override their defaults.

## Run the Workflow

1. Complete the GCP WIF, GCS bucket, and IAM setup.
2. Update the environment values in `.github/workflows/deploy-vm.yml`.
3. Commit and push the configuration to GitHub.
4. Open **Actions** in the GitHub repository.
5. Select **Provision GCP VM with Terraform and WIF**.
6. Choose **Run workflow**.
7. Select `plan`, `apply`, or `destroy`.

Run `plan` first to verify the proposed changes.

## Run Locally

Local execution requires Terraform `1.6` or newer and GCP application-default credentials:

```bash
terraform init -backend-config="bucket=<existing-gcs-bucket>"
terraform validate
terraform plan -var="gcp_project_id=<gcp-project-id>"
terraform apply -var="gcp_project_id=<gcp-project-id>"
terraform destroy -var="gcp_project_id=<gcp-project-id>"
```

Configure local credentials with:

```bash
gcloud auth application-default login
gcloud config set project <gcp-project-id>
```

Do not commit credentials or Terraform state to Git.

## Restrict WIF Access

Configure the Workload Identity Provider attribute mapping and attribute condition so only the intended GitHub repository can impersonate the service account.

A repository-wide condition commonly uses:

```text
assertion.repository == '<github-owner>/<github-repository>'
```

A branch-specific condition can use:

```text
assertion.repository == '<github-owner>/<github-repository>' &&
assertion.ref == 'refs/heads/main'
```

Avoid provider conditions that permit any GitHub repository to impersonate the service account.

## Terraform State

The GCS backend is configured in `vm.tf` without a hard-coded bucket name:

```hcl
backend "gcs" {
  prefix = "terraform/state"
}
```

The workflow supplies the bucket during initialization:

```bash
terraform init -input=false -backend-config="bucket=${TF_BACKEND_BUCKET}"
```

Terraform state can contain sensitive infrastructure metadata. Protect the state bucket with restricted IAM access, versioning, and encryption settings appropriate to your organization.

## Cleanup

To remove the VM and all resources tracked by this configuration:

1. Open **Actions**.
2. Run **Provision GCP VM with Terraform and WIF**.
3. Select `destroy`.

Destroy removes Terraform-managed infrastructure, but it does not delete the GCS state bucket, Workload Identity Pool/provider, or service account.

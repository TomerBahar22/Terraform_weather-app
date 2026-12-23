# Weather Platform: AWS Infrastructure

The AWS infrastructure for the weather app: an EKS cluster, self-hosted GitLab and Jenkins, and the network and access around them. Most of it is created every morning and destroyed every evening to save money, while the data is kept.

| Repo | Contents |
|---|---|
| [**weather-app**](https://github.com/TomerBahar22/weather-app) | the app, its Dockerfile and the Jenkins pipeline |
| [**weather-gitops**](https://github.com/TomerBahar22/weather-gitops) | Helm chart and Argo CD applications |
| **Terraform_weather-app** (this one) | AWS infrastructure |

## Architecture

```mermaid
flowchart TB
    subgraph persistent["persistent/ - applied once, never destroyed"]
        data["ECR, data volumes,<br/>backup buckets, KMS keys"]
    end
    subgraph ephemeral["ephemeral/ - created and destroyed daily"]
        network["network<br/>VPC, subnets, NAT"] --> eks["eks<br/>cluster, Spot nodes, Pod Identity"]
        network --> devtools["devtools<br/>GitLab, Jenkins, ALB, WAF"]
        eks --> devtools
    end
    data -. "looked up by name" .-> eks
    data -. "looked up by name" .-> devtools
```

## Stack and design decisions

Terraform, Terragrunt, EKS, EC2, ALB, WAF, Route 53, ECR, KMS, S3, Jenkins, TFLint, Trivy.

| Decision | Why |
|---|---|
| Separate persistent and ephemeral stacks | The daily destroy can't reach the data. Persistent resources also have `prevent_destroy` |
| Three Terragrunt units with their own state | Smaller plans, and Terragrunt works out the order |
| GitLab and Jenkins on EC2, outside the cluster | They don't depend on the cluster they deploy to |
| EKS Pod Identity, one role per ServiceAccount | Least privilege, with no static AWS keys |
| Spot nodes and one NAT gateway | Lower cost, accepting less availability |
| Private subnets are `/20` | The VPC CNI gives every pod a VPC address |
| Admin access limited to the current public IP, and SSM instead of SSH | No open management ports |

## Layout

```
persistent/          ECR, EBS volumes, S3 buckets, KMS keys
ephemeral/           Terragrunt units: network, eks, devtools
modules/             network, eks, pod-identity, ec2-service, infra-alb, waf
k8s/postgres/        the daily PostgreSQL cluster: new or restored from backup
terraform_as_a_job/  Jenkins pipeline for this repo
```

## Run

You need Terraform 1.10 or later, Terragrunt, an S3 state bucket, a Route 53 zone, an ACM certificate, IAM instance profiles, and AMIs with GitLab and Jenkins installed. Set your own bucket in `ephemeral/root.hcl` and `persistent/`, and put these in `terraform.tfvars`:

| Unit | Variables |
|---|---|
| `ephemeral/eks` | `domain_name`, `admin_principal_arn` |
| `ephemeral/devtools` | `domain_name`, `acm_certificate_arn`, `gitlab_ami`, `jenkins_ami` |

```bash
# Once
cd persistent && terraform init && terraform apply && cd ..

# Every day: network, then eks, then devtools
terragrunt run --all --working-dir ephemeral apply
```

After the apply, a bootstrap script installs Argo CD, which deploys the rest from **weather-gitops**. The bootstrap and teardown scripts are kept local and are not in this repo.

## Tear down

First remove what Kubernetes created (the app's load balancer and the Karpenter nodes), or the VPC can't be deleted. Then run:

```bash
terragrunt run --all --working-dir ephemeral destroy
```

The persistent stack is not touched.

## Status

**Done:** both stacks, all the modules, and daily create and destroy with the data kept.

**In progress:** the Jenkins pipeline for this repo (format, validate, TFLint, Trivy, plan) was moved to Terragrunt, but its Terragrunt version still has to be set. Plans are applied by hand.

**Planned:** publish cleaned-up bootstrap and teardown scripts.

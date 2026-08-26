# Weather App on EKS — Infrastructure

Terraform-managed AWS infrastructure for deploying a weather application on Amazon EKS, with a self-hosted GitLab and Jenkins controller for CI/CD.

**Region:** `eu-north-1`.

**VPC:** `10.0.0.0/16` across two availability zones.

| Subnet | CIDR | Contents |
|---|---|---|
| Public A | `10.0.0.0/24` | NAT gateway, ALB |
| Public B | `10.0.1.0/24` | ALB (2-AZ requirement) |
| Private A | `10.0.16.0/20` | EKS nodes, GitLab, Jenkins |
| Private B | `10.0.32.0/20` | EKS control plane ENIs, node capacity |

Private subnets are `/20` because the AWS VPC CNI assigns every pod a real VPC IP address — pod density is bounded by subnet size, not node count.

---

## Repository structure

terraform_eks/
├── main.tf # module wiring
├── provider.tf # provider config + S3 backend
├── variable.tf # root variables (values live here)
├── locals.tf # admin IP auto-detection
└── modules/
├── infrastructure/
│ ├── network.tf # VPC, subnets, NAT, S3 gateway endpoint
│ ├── eks.tf # cluster, node group, addons
│ ├── compute.tf # GitLab EC2, Jenkins EC2, ECR
│ ├── sg.tf # security groups and rules
│ ├── irsa.tf # namespaces, Jenkins agent SA + IRSA + RBAC
│ ├── output.tf
│ └── variable.tf
└── AWS_ALB/
├── alb.tf # infra ALB, target groups, Route 53
└── variable.tf


Root module holds provider, backend, and variable values. Child modules declare inputs without defaults — the root decides, the children receive.

---

## Prerequisites

- Terraform >= 1.10 (S3 native state locking)
- AWS CLI configured for `eu-north-1`
- An S3 bucket for Terraform state (created once, outside this config)
- A Route 53 hosted zone for your domain
- An ACM certificate covering `*.<your-domain>`
- An IAM instance profile with `AmazonSSMManagedInstanceCore` attached

---

## Usage

```bash
terraform init
terraform plan
terraform apply
```

First apply takes 15–20 minutes, most of it EKS control plane provisioning.

Configure `kubectl`:

```bash
aws eks update-kubeconfig --name $(terraform output -raw cluster_name) --region eu-north-1
kubectl get nodes
```

Shell access to the EC2 instances (no SSH keys, no bastion, no open ports):

```bash
aws ssm start-session --target <instance-id>
```

### Teardown

```bash
terraform destroy
```

Around 10–15 minutes. If the ECR repo has images, the lifecycle policy keeps it small but destroy still needs the repo emptied — `force_delete` on the repo, or empty it manually first.

---

## Terraform breakdown

### infrastructure module

1. **network** — VPC, subnets, NAT, S3 gateway endpoint. Four subnets: 2 public, 2 private; the second public and private exist to satisfy the ALB and EKS two-AZ requirements. The S3 gateway endpoint is a free path to pull from ECR without going through NAT.
2. **eks** — cluster with one node group. Weather app (product + stage) and the Jenkins build agents all run on this node group.
3. **compute** — GitLab EC2, Jenkins EC2 (both outside the cluster), and the ECR repository (immutable tags, scan on push, lifecycle policy).
4. **sg** — security groups and rules.
5. **irsa** — the `jenkins`, `product`, and `stage` namespaces; the Jenkins agent ServiceAccount with its IRSA role (ECR push) and namespaced RBAC to deploy into the app namespaces.

### AWS_ALB module

1. **alb** — the infra ALB, target groups (product/stage on their NodePorts), and Route 53 records. One ALB serves all hosts via host-header listener rules; stage is additionally gated by source IP.

GitLab and Jenkins run **outside** the cluster on EC2: GitLab holds the Terraform that builds the cluster, and Jenkins must be able to run `terraform destroy` against the cluster — neither can live inside the thing it manages.

---

## CI/CD Pipeline

A **Jenkins Multibranch Pipeline** following GitLab Flow. GitLab hosts the code; a push triggers Jenkins via webhook, which runs the `Jenkinsfile` for the pushed branch.

**Branch → environment mapping:**

| Branch | Deploys to | Namespace | NodePort | Access |
|---|---|---|---|---|
| feature branches | nothing (build + lint only) | — | — | — |
| `main` | stage | `stage` | 30081 | IP-restricted to admin |
| `production` | production | `product` | 30080 | public |

**Agents:** Jenkins schedules build agents as pods in the `jenkins` namespace on EKS. Each agent pod runs several containers: `jnlp` (Jenkins connection), `buildkit` (rootless image builds), `aws` (ECR auth), `python` (lint), and `kubectl` (deploy).

**Stages:**

1. **Lint** — `pylint` on the Python source.
2. **ECR login** — fetches an ECR token via the agent's IRSA role, writes it to a shared Docker config.
3. **Build & Push** — rootless BuildKit builds the image and pushes to ECR, tagged `<commit>-<branch>-<build>` (unique per build; ECR is immutable so tags can't be overwritten).
4. **Deploy** (branch-gated) — applies the Deployment + Service for the target namespace, patches in the new image tag, waits for rollout.
5. **Smoke test** (branch-gated) — curls the app through its in-cluster Service to confirm it serves.

**Why rootless BuildKit:** the EKS nodes run containerd, not Docker — there's no daemon for Docker-in-Docker, and rootless avoids privileged containers.

**Registry auth:** agent pods assume an IRSA role granting ECR push — no static credentials.

**Manifests:** `k8s/product/` and `k8s/stage/` each hold a `deployment.yaml` and `service.yaml`; the pipeline applies the set matching the branch.

---

## After each rebuild (destroy → apply)

The cluster gets a new API endpoint and the controller SA token is regenerated, so re-wire Jenkins:

```bash
aws eks update-kubeconfig --name project-eks-cluster --region eu-north-1
```

Create the Jenkins controller ServiceAccount, token, and RBAC:

```bash
kubectl -n jenkins create serviceaccount jenkins-controller

kubectl apply -f - <<EOF
apiVersion: v1
kind: Secret
metadata:
  name: jenkins-controller-token
  namespace: jenkins
  annotations:
    kubernetes.io/service-account.name: jenkins-controller
type: kubernetes.io/service-account-token
---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: jenkins-controller
  namespace: jenkins
rules:
  - apiGroups: [""]
    resources: ["pods", "pods/exec", "pods/log"]
    verbs: ["get", "list", "watch", "create", "delete"]
  - apiGroups: [""]
    resources: ["pods/portforward"]
    verbs: ["create"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: jenkins-controller
  namespace: jenkins
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: jenkins-controller
subjects:
  - kind: ServiceAccount
    name: jenkins-controller
    namespace: jenkins
EOF
```

Pull the token and CA to paste into the Jenkins Kubernetes cloud config:

```bash
kubectl -n jenkins get secret jenkins-controller-token -o jsonpath='{.data.token}' | base64 -d; echo
kubectl -n jenkins get secret jenkins-controller-token -o jsonpath='{.data.ca\.crt}' | base64 -d
```

Then in Jenkins update: cloud **Kubernetes URL** (new endpoint), **credential** (new token), **Jenkins URL** + **tunnel** (new controller private IP from `hostname -I`), and the **GitLab webhook** URL (new controller IP). Baking GitLab/Jenkins AMIs preserves their data across rebuilds, but the instances still get new IPs.
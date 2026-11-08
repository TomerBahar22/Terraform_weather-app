# Weather App on EKS — Infrastructure

Terraform-managed AWS infrastructure for the weather app: an EKS cluster for the app and Jenkins build agents, plus self-hosted GitLab and a Jenkins controller on EC2.

Related repos:
- **weather**: app source and `Jenkinsfile`
- **gitops**: Argo CD applications, the weather chart and per-env values (GitOps)

**Region:** `eu-north-1`

**VPC:** `10.0.0.0/16` across two availability zones.

| Subnet | CIDR | Contents |
|---|---|---|
| Public A | `10.0.0.0/24` | NAT gateway, ALBs |
| Public B | `10.0.1.0/24` | ALBs (2-AZ requirement) |
| Private A | `10.0.16.0/20` | EKS nodes, control plane ENIs, GitLab (`10.0.17.18`), Jenkins (`10.0.19.125`) |
| Private B | `10.0.32.0/20` | EKS nodes, control plane ENIs |

Private subnets are `/20` because the AWS VPC CNI gives every pod a real VPC IP address, so pod density is limited by subnet size, not by node count.

---

## Repository structure

```
terraform/
├── persistent/            # plain Terraform: applied once, never destroyed (ECR, data volumes, backup buckets, KMS keys)
├── ephemeral/             # Terragrunt: applied every morning, destroyed every evening
│   ├── root.hcl           # shared S3 backend, AWS provider and common inputs for every unit below
│   ├── network/           # unit 1/3: VPC, subnets, NAT
│   ├── eks/               # unit 2/3: cluster, node group, Pod Identity roles
│   │   ├── main.tf        # the cluster
│   │   ├── pod-identity.tf  # one role per ServiceAccount that calls AWS
│   │   ├── policies.tf    # IAM permissions for the Pod Identity roles
│   │   ├── policies/lbc.json  # official AWS Load Balancer Controller policy (do not edit)
│   │   ├── data.tf        # persistent resources, looked up by name
│   │   └── locals.tf      # admin IP auto-detection
│   └── devtools/          # unit 3/3: GitLab, Jenkins, infra ALB, WAF
│       ├── data.tf        # the persistent data volumes, looked up by name
│       └── locals.tf      # admin IP auto-detection
│   # every unit also has terragrunt.hcl (include root + dependencies), providers.tf
│   # (provider versions only), variables.tf, outputs.tf, and terraform.tfvars where needed (gitignored)
├── modules/
│   ├── network/           # VPC, subnets per AZ, NAT, routes, S3 gateway endpoint
│   ├── eks/               # cluster, spot node group, add-ons, access entries
│   ├── pod-identity/      # one IAM role bound to one ServiceAccount
│   ├── ec2-service/       # instance + SG + persistent data volume (used for GitLab and Jenkins)
│   ├── infra-alb/         # infra ALB + its SG for GitLab/Jenkins, Route 53 records
│   └── waf/               # WAF web ACL (infra ALB here, the app ALB via its Gateway)
├── bootstrap.sh           # post-apply cluster setup (gitignored)
├── teardown-stacks.sh     # safe destroy of the daily stacks (gitignored)
└── k8s/
    └── postgres/          # the day's CloudNativePG Cluster: restore or initdb (applied by bootstrap.sh)
```

Modules declare their inputs and outputs and never look anything up themselves. Each unit's `data.tf` reads the persistent stack by name; outputs of other units come in as variables through Terragrunt.

### Stacks

| Stack | State key | Lifetime | Contents |
|---|---|---|---|
| `persistent/` | `persistent/terraform.tfstate` | apply once, never destroy | ECR, GitLab/Jenkins/MongoDB data volumes, backup buckets, KMS keys |
| `ephemeral/network/` | `ephemeral/network/terraform.tfstate` | apply and destroy every day | VPC, subnets, NAT, S3 endpoint |
| `ephemeral/eks/` | `ephemeral/eks/terraform.tfstate` | apply and destroy every day | cluster, node group, add-ons, Pod Identity roles |
| `ephemeral/devtools/` | `ephemeral/devtools/terraform.tfstate` | apply and destroy every day | GitLab, Jenkins, infra ALB, WAF, Jenkins → API server rule |

All persistent resources have `prevent_destroy`, and `persistent/` sits outside `ephemeral/`, so a `terragrunt run --all destroy` can never reach it.

### Terragrunt

- **`root.hcl`** generates each unit's `backend.tf` (state key = the unit's path) and `provider.tf` (AWS provider with default tags), and passes the common inputs (`region`, `project_name`, `eks_cluster_name`). The generated files are gitignored.
- **`dependency` blocks** in each `terragrunt.hcl` pass outputs between units: `network` → `eks` (VPC, subnets), `network` + `eks` → `devtools` (VPC, subnets, node and cluster SGs). Terragrunt derives the apply order from them: `network` → `eks` → `devtools`, destroy in reverse.
- **`mock_outputs`** let `validate` and `plan` run before a dependency has been applied (fake IDs, never used by `apply`).
- The Jenkins → API server rule lives in `devtools` (not in the eks module) so `eks` doesn't depend on `devtools`: dependencies only point one way.

---

## Prerequisites

Create these once, outside this config:

- Terraform >= 1.10 (for S3 native state locking) and a recent Terragrunt (`terragrunt run --all`, S3 `use_lockfile`)
- AWS CLI configured for `eu-north-1`
- S3 bucket `tomer-terraform-eks-tfstate` for state
- A Route 53 hosted zone for the domain
- An ACM certificate covering `*.<domain>`
- IAM instance profiles with `AmazonSSMManagedInstanceCore`:
  - `SSMInstanceRole` for GitLab
  - `SSM_EKSInstanceRole` for Jenkins (the role must have the same name; it also gets an EKS access entry)
- Baked AMIs for GitLab and Jenkins

`ephemeral/eks/terraform.tfvars`:

```hcl
domain_name         = "<domain>"
admin_principal_arn = "arn:aws:iam::<account-id>:user/<you>"
```

`ephemeral/devtools/terraform.tfvars`:

```hcl
gitlab_ami          = "ami-..."
jenkins_ami         = "ami-..."
domain_name         = "<domain>"
acm_certificate_arn = "arn:aws:acm:eu-north-1:<account-id>:certificate/..."
```

---

## Usage

### Daily

```bash
terragrunt run --all --working-dir ephemeral apply   # network -> eks -> devtools
./bootstrap.sh
# ... work ...
./teardown-stacks.sh
```

The `eks` apply takes 15–20 minutes, most of it for the EKS control plane. To preview first: `terragrunt run --all --working-dir ephemeral plan`.

**Admin IP:** `eks/` and `devtools/` each have a `locals.tf` that detects your current public IP. Only that IP can reach the EKS public endpoint and the GitLab and Jenkins listener rules. If you switch networks, run the apply above again.

**Cluster add-ons and apps** are not installed by Terraform, and mostly not by scripts either: they come from the **gitops** repo through Argo CD (Load Balancer Controller, ExternalDNS, monitoring, cert-manager, the CloudNativePG and MongoDB operators, Redis, MongoDB, Jenkins RBAC, the weather app). After apply, run `./bootstrap.sh`. It expects `gitops` to be cloned next to this repo, and installs only what git can't hold:
1. Installs Argo CD
2. Registers the `gitops` repo in Argo CD
3. Creates the secrets (app, MongoDB, Postgres, Grafana admin)
4. Applies the Argo CD root app, which deploys everything else
5. Waits for the app ALB (ExternalDNS points the hosts at it)
6. Creates the day's Postgres Cluster (restore from S3, or a fresh database on the first day)

### Monitoring

Argo CD installs **kube-prometheus-stack** (pinned chart version) into the `monitoring` namespace (`gitops/apps/monitoring.yaml`, values in `gitops/values/monitoring.yaml`):

- Prometheus (1 day retention, in-pod storage, so it starts empty every day), Grafana, node-exporter, kube-state-metrics. Alertmanager and the default alert rules are off.
- Prometheus scrapes every `ServiceMonitor` in the cluster. The weather chart ships one per environment, scraping the app's metrics port (9200, not routed by the HTTPRoute).
- Grafana: **not exposed**, reached through a port-forward on `http://localhost:3000`. User `admin`; the password is generated once per cluster by `bootstrap.sh`:
  ```bash
  kubectl -n monitoring port-forward svc/grafana 3000:80
  kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d; echo
  ```
- Dashboards: the built-in **Kubernetes / Compute Resources / Namespace (Pods)** for pod CPU/memory per environment, and **Weather App** (`gitops/manifests/monitoring-dashboards/weather-dashboard.yaml`): requests and latency per route, WeatherAPI calls by result and latency, pod CPU/memory/restarts, for stage or prod.

Configure `kubectl`:

```bash
aws eks update-kubeconfig --name $(terraform -chdir=ephemeral/eks output -raw cluster_name) --region eu-north-1
kubectl get nodes
```

Shell access to GitLab and Jenkins (no SSH keys, no bastion, no open ports):

```bash
aws ssm start-session --target <instance-id>
```

### Teardown

Run `./teardown-stacks.sh`. Don't run a plain `terragrunt run --all destroy`: the app ALB is created by the Load Balancer Controller and Karpenter's nodes by Karpenter, not Terraform, so they must be deleted first or the VPC destroy will hang.

The script:
1. Takes a Vault Raft snapshot to S3 (and stops before deleting anything if that fails)
2. Takes a final Postgres backup, deletes the Argo CD Applications (the controllers keep running), then the HTTPRoutes, the Gateway and the MongoDB resource while the LB Controller, ExternalDNS and the MongoDB operator are still alive, then the Karpenter NodePool (Karpenter removes its own nodes)
3. Waits for the app ALB to be removed
4. Cleans up any leftover Karpenter nodes and `k8s-*` ALBs, target groups and security groups
5. Waits for ExternalDNS to remove the `stage` and `weather` records, and deletes any left over (A and TXT)
6. Runs `terragrunt run --all destroy` in `ephemeral/` (devtools → eks → network) and exits with an error if it fails
7. Checks that every unit's state is empty, no `k8s-*` ALBs are left, and the data volumes are detached

ECR and the data volumes are in the persistent stack, so destroy doesn't touch them. On destroy, Terraform stops each instance before detaching its data volume, so the filesystem is unmounted cleanly.

### Persistent data

GitLab and Jenkins keep their data on EBS volumes from `persistent/`, not on the root disk. At boot, the instance user data (`mount_data.sh.tpl`):
1. waits for the volume to be attached
2. stops Docker
3. mounts the volume over the data directory
4. starts Docker again

| Instance | Data directory (`gitlab_data_path` / `jenkins_data_path`) |
|---|---|
| GitLab | `/srv/gitlab` (the `GITLAB_HOME` bind mounts) |
| Jenkins | `/var/lib/docker/volumes/jenkins_jenkins_home/_data` (the `jenkins_home` Docker volume) |

The very first time a volume is used, the script formats it and copies in the data already on the AMI. From then on, the AMIs only need rebuilding when the OS or Docker setup changes, not to save data. Boot log: `/var/log/mount-data.log`.

### First-time setup of the persistent stack (one time only)

1. Check the data paths on the running instances (or the AMIs) match the table above:
   ```bash
   docker volume inspect jenkins_jenkins_home --format '{{ .Mountpoint }}'   # on Jenkins
   docker inspect gitlab --format '{{ range .Mounts }}{{ .Source }} {{ end }}' # on GitLab
   ```
   If they differ, set `gitlab_data_path` / `jenkins_data_path` in `ephemeral/devtools/terraform.tfvars`.
2. Make sure the AMIs have the latest data, since this copy is what gets seeded onto the volumes.
3. Create the persistent stack. It adopts the existing ECR repository through an `import` block; nothing is recreated:
   ```bash
   cd persistent && terraform init && terraform apply
   ```
4. Then `terragrunt run --all --working-dir ephemeral apply`.

After that, the daily cycle is unchanged.

---

## Terraform breakdown

Each module has the same four files: `main.tf`, `variables.tf`, `outputs.tf`, `versions.tf`.

### network

VPC with one public and one private subnet per AZ, keyed by AZ name (`aws_subnet.private["eu-north-1a"]`), a single NAT gateway in the first AZ, and an S3 gateway endpoint. The endpoint is free and keeps ECR layer pulls off the NAT. Outputs `private_subnet_ids_by_az`, so callers pick the data volumes' AZ (`data_az`) by name.

### eks

The cluster (the one registry module allowed on this project) with one spot node group in `data_az` (2–3 nodes; several instance types so more spot capacity pools are available). Add-ons: vpc-cni, kube-proxy, coredns, eks-pod-identity-agent, aws-ebs-csi-driver. The node role has a fixed name (`<cluster>-node`) so Karpenter's EC2NodeClass can use it. Access entries:
- `admin_principal_arn` gets cluster admin (not whoever runs apply: `enable_cluster_creator_admin_permissions` is off)
- the Jenkins controller role (`SSM_EKSInstanceRole`) gets Edit on the `jenkins` namespace

The Jenkins → API server (443) rule is created in `ephemeral/devtools`, which owns the Jenkins SG; the module's `api_access` input is unused. The EBS CSI role comes from `pod-identity` with `create_association = false`: the add-on creates the association itself, so the driver has credentials from its first start.

### pod-identity

One IAM role for one ServiceAccount through EKS Pod Identity: trust policy, inline and/or managed policies, and the association. No static AWS keys anywhere. Called from `ephemeral/eks/pod-identity.tf` (policies in `policies.tf`), plus once inside the eks module:

| Call | ServiceAccount | Permissions |
|---|---|---|
| `build_pod_identity` | `jenkins/jenkins-agent` (`gitops/manifests/jenkins`) | push to the ECR repository, sign with the cosign KMS key |
| `lbc_pod_identity` | `kube-system/aws-load-balancer-controller` | the official LBC policy |
| `pg_backup_pod_identity` | `postgres/weather-pg` (created by CNPG) | read/write the backup bucket |
| `external_dns_pod_identity` | `external-dns/external-dns` (ExternalDNS chart) | change records in the hosted zone |
| `terraform_plan_pod_identity` | `jenkins/jenkins-terraform` | `ReadOnlyAccess` (Terraform CI plans) |
| `kyverno_pod_identity` | `kyverno/kyverno-admission-controller` | read image signatures from ECR |
| `vault_pod_identity` | `vault/vault` | auto-unseal with the Vault KMS key |
| `karpenter_pod_identity` | `karpenter/karpenter` | launch/terminate its nodes, pass the node role |
| `eks` → `ebs_csi_pod_identity` | `kube-system/ebs-csi-controller-sa` | `AmazonEBSCSIDriverPolicy` |

### ec2-service

A service on its own EC2 instance: security group (`ingress_rules` map, one rule per source), instance with a fixed private IP, IMDSv2 required, encrypted gp3 root disk, and its persistent data volume attached (`mount_data.sh.tpl`, see below). A precondition stops the apply if the data volume and the subnet are in different AZs. Called twice:
- **gitlab** (`10.0.17.18`): HTTP from the infra ALB, Jenkins and the EKS nodes
- **jenkins** (`10.0.19.125`): 8080 from the infra ALB, GitLab and the nodes, and 50000 (agent connections) from the nodes

### infra-alb

The infra ALB for `gitlab.<domain>` and `jenkins.<domain>`, with its own security group. HTTP redirects to HTTPS. Each host has a listener rule that requires both the host header and the admin source IP. Everything else gets the default fixed 404. Route 53 alias records for both hosts are created here. The hosted zone itself is only read, never managed.

The weather app does **not** use this ALB. Its ALB is created by the Load Balancer Controller from the shared Gateway in `gitops/manifests/gateway`; each env adds an HTTPRoute from `gitops/charts/weather`, with `target-type: ip` straight to the pods. The WAF gets a new ARN every day, so `bootstrap.sh` sets it on the Gateway's LoadBalancerConfiguration (output `waf_web_acl_arn`).

GitLab and Jenkins run **outside** the cluster on EC2, so they don't depend on the cluster they build and deploy to.

---

## CI/CD

GitLab hosts the code. A push triggers a Jenkins Multibranch Pipeline through a webhook. Jenkins builds the image and records the new tag in Git, and Argo CD deploys it (GitOps). Jenkins has no write access to the app namespaces.

**Agents:** pods in the `jenkins` namespace with these containers:
- `jnlp`: connection to the Jenkins controller and git
- `python`: lint
- `aws`: ECR login
- `buildkit`: rootless image builds; the nodes run containerd and there's no Docker daemon

**Image tag:** taken from the `VERSION` file in the `weather` repo. ECR tags are immutable, so `VERSION` must be bumped for every release.

| Branch | Pipeline | Result |
|---|---|---|
| `main` | lint → build & push `weather-app:<VERSION>` | image in ECR |
| `stage` | check the image exists → set the tag in `gitops/envs/stage/values.yaml` | Argo CD auto-syncs `weather-stage` |
| `production` | check the image exists → set the tag in `gitops/envs/prod/values.yaml` | sync `weather-product` manually in Argo CD |

| Environment | Namespace | Host | Access |
|---|---|---|---|
| stage | `weather-stage` | `stage.<domain>` | source-IP restricted (`sourceIps` in `stage/values.yaml`) |
| prod | `weather-product` | `weather.<domain>` | public |

---

## After each rebuild (destroy → apply)

GitLab and Jenkins keep their fixed private IPs, so the GitLab webhook, the Jenkins URL and tunnel, and the Argo CD repo URL do not change.

The cluster does get a new API endpoint and a new controller token. `bootstrap.sh` prints the new URL, token and CA. Paste them into **Manage Jenkins → Clouds → Kubernetes**.

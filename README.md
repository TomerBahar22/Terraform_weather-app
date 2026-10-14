# Weather App on EKS — Infrastructure

Terraform-managed AWS infrastructure for the weather app: an EKS cluster for the app and Jenkins build agents, plus self-hosted GitLab and a Jenkins controller on EC2.

Related repos:
- **weather**: app source, `Jenkinsfile`, and the `jenkins-bootstrap` chart
- **weather-deploy**: Helm charts and Argo CD applications (GitOps)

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
├── main.tf              # module wiring
├── provider.tf          # providers + S3 backend
├── variable.tf          # root variables and defaults
├── terraform.tfvars     # environment values (gitignored)
├── locals.tf            # admin IP auto-detection
├── bringup.sh           # post-apply cluster setup (gitignored)
├── teardown.sh          # safe destroy (gitignored)
├── output.tf
├── persistent/          # separate stack, never destroyed: ECR + GitLab/Jenkins data volumes
├── k8s/
│   ├── monitoring-values.yaml  # kube-prometheus-stack values (installed by bringup.sh)
│   └── weather-dashboard.yaml  # Grafana dashboard for the weather app
│   └── n8n/                    # pipeline analyser agent (see below)
│       ├── n8n.yaml                     # Deployment/Service/Ingress (envsubst by bringup.sh)
│       ├── credentials.template.json    # credential placeholders, filled from ~/.n8n-agent.env
│       ├── agent.env.example            # template for ~/.n8n-agent.env
│       ├── build_pipeline_analyser.py   # generates the workflow JSON (edit this, not the JSON)
│       └── workflows/pipeline-analyser.json
└── modules/
    ├── infrastructure/
    │   ├── network.tf          # VPC, subnets, NAT, S3 gateway endpoint
    │   ├── eks.tf              # cluster, spot node group, addons, access entries
    │   ├── compute.tf          # GitLab EC2, Jenkins EC2, data volume attachments
    │   ├── mount_data.sh.tpl   # boot script: mounts the data volume before the containers start
    │   ├── sg.tf               # security groups and rules
    │   ├── pod_identity.tf     # IAM roles + Pod Identity for build agents and LB controller
    │   ├── lbc_iam_policy.json # official AWS Load Balancer Controller policy (do not edit)
    │   ├── output.tf
    │   └── variable.tf
    └── AWS_ALB/
        ├── alb.tf              # infra ALB for GitLab/Jenkins, Route 53 records
        ├── output.tf
        └── variable.tf
```

The root module holds the providers, the backend and the variable values. Child modules declare their inputs, and the root passes the values in.

### Two stacks

| Stack | State key | Lifetime | Contents |
|---|---|---|---|
| `persistent/` | `persistent/terraform.tfstate` | apply once, never destroy | ECR repository + lifecycle policy, GitLab data volume (20 GiB), Jenkins data volume (10 GiB) |
| root (daily) | `infra/terraform.tfstate` | apply and destroy every day | everything else |

The daily stack finds the persistent resources by name (data sources), so the two stacks share no state. All persistent resources have `prevent_destroy`.

---

## Prerequisites

Create these once, outside this config:

- Terraform >= 1.10 (for S3 native state locking)
- AWS CLI configured for `eu-north-1`
- S3 bucket `tomer-terraform-eks-tfstate` for state
- A Route 53 hosted zone for the domain
- An ACM certificate covering `*.<domain>`
- IAM instance profiles with `AmazonSSMManagedInstanceCore`:
  - `SSMInstanceRole` for GitLab
  - `SSM_EKSInstanceRole` for Jenkins (the role must have the same name; it also gets an EKS access entry)
- Baked AMIs for GitLab and Jenkins

`terraform.tfvars`:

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
terraform apply
./bringup.sh
# ... work ...
./teardown.sh
```

The first apply takes 15–20 minutes, most of it for the EKS control plane.

**Admin IP:** `locals.tf` detects your current public IP. Only that IP can reach the EKS public endpoint and the GitLab and Jenkins listener rules. If you switch networks, run `terraform apply` again.

**Cluster add-ons and apps** are not installed by Terraform. After apply, run `./bringup.sh`. It expects `weather` and `weather-deploy` to be cloned next to this repo. It:
1. Installs the AWS Load Balancer Controller and Argo CD
2. Registers the `weather-deploy` repo in Argo CD
3. Creates the Jenkins namespace, service accounts and the app secrets
4. Installs monitoring: Prometheus + Grafana (see below)
5. Installs n8n with the pipeline analyser agent, if `~/.n8n-agent.env` is filled in (see below)
6. Applies the Argo CD root app
7. Points the stage, prod, Grafana and n8n DNS records at the app ALB

### Monitoring

`bringup.sh` installs **kube-prometheus-stack** (pinned chart version) into the `monitoring` namespace, with `k8s/monitoring-values.yaml`:

- Prometheus (1 day retention, in-pod storage, so it starts empty every day), Grafana, node-exporter, kube-state-metrics. Alertmanager and the default alert rules are off.
- Prometheus scrapes every `ServiceMonitor` in the cluster. The weather chart ships one per environment, scraping the app's metrics port (9200, not routed by the Ingress).
- Grafana: `https://grafana.<domain>`, on the shared app ALB, **only reachable from the admin IP**. User `admin`; the password is generated once per cluster:
  ```bash
  kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d; echo
  ```
- Dashboards: the built-in **Kubernetes / Compute Resources / Namespace (Pods)** for pod CPU/memory per environment, and **Weather App** (`k8s/weather-dashboard.yaml`): requests and latency per route, WeatherAPI calls by result and latency, pod CPU/memory/restarts, for stage or prod.

Configure `kubectl`:

```bash
aws eks update-kubeconfig --name $(terraform output -raw cluster_name) --region eu-north-1
kubectl get nodes
```

Shell access to GitLab and Jenkins (no SSH keys, no bastion, no open ports):

```bash
aws ssm start-session --target <instance-id>
```

### Pipeline analyser agent (n8n)

When a Jenkins build fails, the agent analyses the log, finds the root cause, opens a fix **merge request** in GitLab (never merges) and emails a report.

```
Jenkins post { failure } ──▶ n8n webhook (in-cluster, X-Webhook-Secret)
  ──▶ build log from Jenkins (10.0.19.125:8080) ──▶ failing stage + error lines
  ──▶ repo files at the failing commit from GitLab (10.0.17.18)
  ──▶ Gemini (JSON: category, root cause, evidence, fixable, changes)
  ──▶ guardrails ──▶ fixable? branch ai-fix/<branch>-<build> + commit + MR into the failing branch
  ──▶ email (Gmail SMTP): root cause, evidence, suggested fix, MR link
```

- **Never merges:** the GitLab token is a **Developer** project access token on `weather`; protected branches only allow Maintainers to merge or push.
- **Guardrails:** an MR is opened only for `code`/`config` failures with medium/high confidence, in `weather`, changing at most 3 files that the model was shown (no new files, no secrets/`.env`). Everything else (infra, flaky, unknown, refused changes) gets the email only. `ai-fix/*` branches are never analysed, so a bad fix can't loop.
- **Rebuilt daily from git:** n8n's database lives in the pod. At start, an init container imports the credentials (built by `bringup.sh` from `~/.n8n-agent.env`) and `workflows/*.json`, and publishes them. **Changes made in the n8n UI are lost** at the next restart: make them in `build_pipeline_analyser.py`, run it, commit the JSON, re-run `bringup.sh`.
- **Setup:** copy `k8s/n8n/agent.env.example` to `~/.n8n-agent.env` (`chmod 600`) and fill it in; add the same webhook secret in Jenkins as a Secret text credential with ID `n8n-webhook-secret`. Without the file, `bringup.sh` skips n8n.
- **UI:** `https://n8n.<domain>` (admin IP only), login = `N8N_OWNER_EMAIL` / `N8N_OWNER_PASSWORD` from `~/.n8n-agent.env`. Executions show each run step by step.

### Teardown

Run `./teardown.sh`. Don't run a plain `terraform destroy`: the app ALB is created by the Load Balancer Controller, not Terraform, so it must be deleted first or the VPC destroy will hang.

The script:
1. Deletes the Argo CD apps and Ingresses
2. Waits for the app ALB to be removed
3. Cleans up any leftover `k8s-*` ALBs, target groups and security groups
4. Removes the `stage`, `weather`, `grafana` and `n8n` DNS records that `bringup.sh` created
5. Runs `terraform destroy` and exits with an error if it fails
6. Checks that the state is empty, no `k8s-*` ALBs are left, and the data volumes are detached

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
   If they differ, set `gitlab_data_path` / `jenkins_data_path` in `modules/infrastructure/variable.tf`.
2. Make sure the AMIs have the latest data, since this copy is what gets seeded onto the volumes.
3. Create the persistent stack. It adopts the existing ECR repository through an `import` block; nothing is recreated:
   ```bash
   cd persistent && terraform init && terraform apply
   ```
4. Back in the root, `terraform init` then `terraform apply`. The `removed` blocks make the daily stack forget ECR without deleting it.

After that, the daily cycle is unchanged.

---

## Terraform breakdown

### infrastructure module

1. **network**: VPC, 2 public and 2 private subnets, a single NAT gateway, and an S3 gateway endpoint. The endpoint is free and keeps ECR layer pulls off the NAT.
2. **eks**: the cluster with one spot node group (1–3 nodes; several instance types so more spot capacity pools are available). Addons: vpc-cni, kube-proxy, coredns, eks-pod-identity-agent. Access entries:
   - the IAM principal running `terraform apply` gets cluster admin
   - the Jenkins controller role (`SSM_EKSInstanceRole`) gets Edit on the `jenkins` namespace
3. **compute**: GitLab and Jenkins EC2 instances with fixed private IPs, IMDSv2 required and encrypted gp3 disks, each with its persistent data volume attached. ECR is read from the persistent stack (immutable tags, scan on push, lifecycle policy: untagged images expire after 1 day; the 20 most recent are kept).
4. **sg**: security groups for the infra ALB, GitLab and Jenkins.
   - GitLab accepts HTTP from the ALB, Jenkins and the EKS nodes.
   - Jenkins accepts 8080 from the ALB, GitLab and the nodes, and 50000 (agent connections) from the nodes.
   - The EKS API accepts 443 from Jenkins.
5. **pod_identity**: IAM roles bound to service accounts through EKS Pod Identity, so no static AWS keys are needed:
   - `jenkins/jenkins-agent` can push to the ECR repository (the service account is created by the `jenkins-bootstrap` chart)
   - `kube-system/aws-load-balancer-controller` gets the Load Balancer Controller permissions

### AWS_ALB module

1. **alb**: the infra ALB for `gitlab.<domain>` and `jenkins.<domain>`. HTTP redirects to HTTPS. Each host has a listener rule that requires both the host header and the admin source IP. Everything else gets the default fixed 404. Route 53 alias records for both hosts are created here. The hosted zone itself is only read, never managed.

The weather app does **not** use this ALB. Its ALB is created by the Load Balancer Controller from the Ingress in `weather-deploy` (shared group `weather-app`), with `target-type: ip` straight to the pods.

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
| `stage` | check the image exists → set the tag in `weather-deploy/stage/values.yaml` | Argo CD auto-syncs `weather-stage` |
| `production` | check the image exists → set the tag in `weather-deploy/prod/values.yaml` | sync `weather-product` manually in Argo CD |

| Environment | Namespace | Host | Access |
|---|---|---|---|
| stage | `weather-stage` | `stage.<domain>` | source-IP restricted (`sourceIps` in `stage/values.yaml`) |
| prod | `weather-product` | `weather.<domain>` | public |

---

## After each rebuild (destroy → apply)

GitLab and Jenkins keep their fixed private IPs, so the GitLab webhook, the Jenkins URL and tunnel, and the Argo CD repo URL do not change.

The cluster does get a new API endpoint and a new controller token. `bringup.sh` prints the new URL, token and CA. Paste them into **Manage Jenkins → Clouds → Kubernetes**.

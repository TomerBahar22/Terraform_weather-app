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

```
terraform_eks/
├── main.tf                     # module wiring
├── provider.tf                 # provider config + S3 backend
├── variable.tf                 # root variables (values live here)
├── locals.tf                   # admin IP auto-detection
└── modules/
    ├── infrastructure/
    │   ├── network.tf          # VPC, subnets, NAT, S3 gateway endpoint
    │   ├── eks.tf              # cluster, node group, addons
    │   ├── compute.tf          # GitLab EC2, Jenkins EC2, ECR
    │   ├── sg.tf               # security groups and rules
    │   ├── output.tf
    │   └── variable.tf
    └── AWS_ALB/
        ├── alb.tf              # infra ALB, target groups, Route 53
        └── variable.tf
```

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

Around 10–15 minutes. Currently safe as a bare command — see *Known constraints* for when that changes.

---
## infrastructure child module 
1. **network**: VPC, subnets, NAT, S3 gateway endpoint 
   1. **VPC** have four subnets 2 public , 2 private and 1 public and 1 private are dummys for ALB , cluster requierments . the S3 gateway endpoint is a free gateway to connect to ecr
2. **EKS**: cluster, node group, addons 
   1. cluster have one node group that my deployemnt of weather production and staging lives also jenkins agent live there 
3. **compute**:GitLab EC2, Jenkins EC2, ECR , 
4. **sg**: security groups and rules
5. **variables**

## AWS ALB
1. **alb**: nfra ALB, target groups, Route 53
2. **variables**


```bash
aws eks update-kubeconfig --name project-eks-cluster --region eu-north-1
```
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
```bash
kubectl -n jenkins get secret jenkins-controller-token \
  -o jsonpath='{.data.token}' | base64 -d; echo
```
```bash
kubectl -n jenkins get secret jenkins-controller-token \
  -o jsonpath='{.data.ca\.crt}' | base64 -d
  ```
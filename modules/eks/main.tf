# EKS cluster (the one registry module this project allows), its Spot node
# group, add-ons, access entries, and who may reach the API server.

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  name               = var.cluster_name
  kubernetes_version = var.kubernetes_version

  # Public endpoint for the admin IP only. Nodes and Jenkins use the private endpoint.
  endpoint_public_access       = true
  endpoint_public_access_cidrs = ["${var.admin_ip}/32"]
  endpoint_private_access      = true

  # vpc-cni and kube-proxy MUST install before the node group exists.
  addons = {
    vpc-cni = {
      most_recent    = true
      before_compute = true
      # add network policy support to the CNI plugin
      configuration_values = jsonencode({
        enableNetworkPolicy = "true"
        env = {
          ENABLE_PREFIX_DELEGATION = "true" # /28 prefixes per ENI slot -> up to 110 pods per node
          WARM_PREFIX_TARGET       = "1"    # keep one spare prefix ready, so new pods start fast
        }
      })
    }
    kube-proxy = {
      most_recent    = true
      before_compute = true
    }
    coredns = {
      most_recent = true
    }
    eks-pod-identity-agent = {
      most_recent    = true
      before_compute = true
    }
    # The add-on creates its own Pod Identity association, so the driver has
    # credentials from its first start (see ebs_csi_pod_identity below).
    aws-ebs-csi-driver = {
      most_recent = true
      pod_identity_association = [{
        role_arn        = module.ebs_csi_pod_identity.role_arn
        service_account = "ebs-csi-controller-sa"
      }]
    }
  }

  vpc_id                   = var.vpc_id
  subnet_ids               = var.subnet_ids
  control_plane_subnet_ids = var.subnet_ids

  node_security_group_tags = { # tag for Karpenter to find the cluster
    "karpenter.sh/discovery" = var.cluster_name
  }

  # Istio: API server → istiod admission webhook (sidecar injection/validation)
  node_security_group_additional_rules = {
    istio_webhook = {
      description                   = "Control plane to istiod webhook"
      protocol                      = "tcp"
      from_port                     = 15017
      to_port                       = 15017
      type                          = "ingress"
      source_cluster_security_group = true
    }

  }


  eks_managed_node_groups = {
    default = {
      subnet_ids = var.node_subnet_ids
      # 2 nodes: one node hits the pod limit (29-35 pods per .large with the VPC CNI)
      min_size     = 2
      max_size     = 3
      desired_size = 2

      # Spot capacity is per instance type per AZ. Several types means
      # several pools, so one exhausted pool does not mean zero nodes.
      instance_types = var.node_instance_types
      capacity_type  = "SPOT"
      disk_size      = 50
      # fixed name for karpenter roles
      iam_role_use_name_prefix = false                      # removed the random suffix 
      iam_role_name            = "${var.cluster_name}-node" # set a fixed name

    }
  }

  # Grants cluster-admin to whichever IAM principal runs terraform apply.
  enable_cluster_creator_admin_permissions = false

  access_entries = {
    admin = {
      principal_arn = var.admin_principal_arn
      policy_associations = {
        admin = {
          policy_arn   = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = { type = "cluster" }
        }
      }
    }
    jenkins_controller = {
      principal_arn = var.jenkins_principal_arn

      policy_associations = {
        agents = {
          policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"
          access_scope = {
            type       = "namespace"
            namespaces = [var.jenkins_namespace]
          }
        }
      }
    }
  }

  tags = {
    Terraform = "true"
  }
}


# EBS CSI driver role. No association here: the add-on above creates it.
module "ebs_csi_pod_identity" {
  source = "../pod-identity"

  name               = "${var.project_name}-ebs-csi-driver"
  create_association = false
  managed_policy_arns = {
    ebs_csi = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
  }
}


# Private access to the API server (443) from outside the cluster, e.g. the
# Jenkins controller. The rule lives here because this module owns the
# cluster security group.
resource "aws_vpc_security_group_ingress_rule" "api_access" {
  for_each = var.api_access

  security_group_id            = module.eks.cluster_security_group_id
  referenced_security_group_id = each.value.security_group_id
  from_port                    = 443
  to_port                      = 443
  ip_protocol                  = "tcp"
  description                  = each.value.description
}

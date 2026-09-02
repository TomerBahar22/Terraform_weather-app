module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  name               = var.eks_cluster_name
  kubernetes_version = var.kubernetes_version

  # default. Nodes and Jenkins use the private endpoint.
  endpoint_public_access       = true
  endpoint_public_access_cidrs = ["${var.admin_ip}/32"]
  endpoint_private_access      = true

  # vpc-cni and kube-proxy MUST install before the node group exists.
  addons = {
    vpc-cni = {
      most_recent    = true
      before_compute = true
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
  }

  vpc_id                   = aws_vpc.main.id
  subnet_ids               = aws_subnet.private[*].id
  control_plane_subnet_ids = aws_subnet.private[*].id

  eks_managed_node_groups = {
    default = {
      min_size     = 1
      max_size     = 3
      desired_size = 1

      # Spot capacity is per instance type per AZ. Several types means
      # several pools, so one exhausted pool does not mean zero nodes.
      instance_types = var.node_instance_types
      capacity_type  = "SPOT"
      disk_size      = 50
    }
  }

  # Grants cluster-admin to whichever IAM principal runs terraform apply.
  enable_cluster_creator_admin_permissions = true


    access_entries = {
    build = {
      principal_arn = aws_iam_role.build.arn

      policy_associations = {
        deploy = {
          policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"
          access_scope = {
            type       = "namespace"
            namespaces = [var.product_app_namespace , var.stage_app_namespace]
          }
        }
      }
    }

    jenkins_controller = {
      principal_arn = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/${var.jenkins_instance_profile_name}"

      policy_associations = {
        agents = {
          policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"
          access_scope = {
            type       = "namespace"
            namespaces = ["jenkins"]
          }
        }
      }
    }
  }

  tags = {
    Terraform = "true"
  }
}


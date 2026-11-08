# Daily stack 2/3: the EKS cluster and its node group. Pod Identity roles: pod-identity.tf
module "eks" {
  source = "../modules/eks"

  project_name        = var.project_name
  cluster_name        = var.eks_cluster_name
  kubernetes_version  = var.kubernetes_version
  vpc_id              = local.network.vpc_id
  subnet_ids          = local.network.private_subnet_ids
  node_subnet_ids     = [local.network.data_subnet_id]
  node_instance_types = var.node_instance_types
  admin_ip            = local.my_ip
  admin_principal_arn = var.admin_principal_arn

  # the Jenkins instance role has the same name as its instance profile
  jenkins_principal_arn = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/${var.jenkins_instance_profile_name}"
  jenkins_namespace     = var.build_namespace

  # Jenkins -> API server access: added by ../devtools (it owns the Jenkins SG)
}

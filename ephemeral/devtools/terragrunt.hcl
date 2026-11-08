include "root" {
  path = find_in_parent_folders("root.hcl")
}

dependency "network" {
  config_path = "../network"

  # Placeholder outputs, used only while network has no state yet, so init, validate and plan still work
  mock_outputs = {
    vpc_id            = "vpc-00000000"
    vpc_cidr          = "10.0.0.0/16"
    public_subnet_ids = ["subnet-00000000", "subnet-11111111"]
    data_subnet_id    = "subnet-00000000"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan"]
}

dependency "eks" {
  config_path = "../eks"

  # Same idea: placeholders while eks has no state yet
  mock_outputs = {
    node_security_group_id    = "sg-00000000"
    cluster_security_group_id = "sg-11111111"
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan"]
}

inputs = {
  vpc_id                    = dependency.network.outputs.vpc_id
  vpc_cidr                  = dependency.network.outputs.vpc_cidr
  public_subnet_ids         = dependency.network.outputs.public_subnet_ids
  data_subnet_id            = dependency.network.outputs.data_subnet_id
  node_security_group_id    = dependency.eks.outputs.node_security_group_id
  cluster_security_group_id = dependency.eks.outputs.cluster_security_group_id
}

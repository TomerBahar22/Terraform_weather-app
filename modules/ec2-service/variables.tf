variable "name" {
  description = "Instance Name tag; also the security group name prefix"
  type        = string
}

variable "description" {
  description = "Security group description (shown in the AWS console)"
  type        = string
}

variable "role" {
  description = "Role tag, e.g. scm or ci"
  type        = string
}

variable "vpc_id" {
  description = "VPC for the security group"
  type        = string
}

variable "subnet_id" {
  description = "Private subnet; must be in the data volume's AZ"
  type        = string
}

variable "private_ip" {
  description = "Fixed private IP; other components reach the service by it"
  type        = string
}

variable "ami" {
  description = "AMI to launch. Later AMI changes are ignored, so a new AMI needs a replace"
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
}

variable "instance_profile_name" {
  description = "IAM instance profile; needs at least SSM Session Manager access"
  type        = string
}

variable "root_volume_size" {
  description = "Root disk size in GiB"
  type        = number
  default     = 50
}

variable "data_volume_id" {
  description = "Persistent EBS volume to attach (from the persistent stack)"
  type        = string
}

variable "data_volume_az" {
  description = "AZ of the data volume; must match the subnet's AZ (checked before create)"
  type        = string
}

variable "data_path" {
  description = "Host directory the data volume is mounted over at boot"
  type        = string
}

variable "ingress_rules" {
  description = "Allowed inbound TCP: label => { port, source_security_group_id, description }"
  type = map(object({
    port                     = number
    source_security_group_id = string
    description              = string
  }))
  default = {}
}

variable "egress_description" {
  description = "Description of the allow-all outbound rule"
  type        = string
  default     = "All outbound via NAT"
}

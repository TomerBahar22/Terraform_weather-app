variable "name" {
  description = "Instance Name tag; also the security group name prefix"
  type        = string
}

variable "description" {
  description = "Security group description"
  type        = string
}

variable "role" {
  description = "Role tag (e.g. scm, ci)"
  type        = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_id" {
  description = "Private subnet; must be in the data volume's AZ"
  type        = string
}

variable "private_ip" {
  description = "Fixed private IP (other components address the service by it)"
  type        = string
}

variable "ami" {
  type = string
}

variable "instance_type" {
  type = string
}

variable "instance_profile_name" {
  description = "IAM instance profile (SSM access)"
  type        = string
}

variable "root_volume_size" {
  description = "GiB"
  type        = number
  default     = 50
}

variable "data_volume_id" {
  description = "Persistent EBS volume (from the persistent stack)"
  type        = string
}

variable "data_volume_az" {
  description = "AZ of the data volume; checked against the subnet's AZ"
  type        = string
}

variable "data_path" {
  description = "Host directory the data volume is mounted over"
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

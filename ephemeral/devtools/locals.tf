# Detects the public IP of whichever network I'm on, unless admin_ip is given (CI)
data "http" "my_ip" {
  count = var.admin_ip == "" ? 1 : 0
  url   = "https://ipv4.icanhazip.com"
}

locals {
  my_ip = var.admin_ip != "" ? var.admin_ip : chomp(data.http.my_ip[0].response_body)
}
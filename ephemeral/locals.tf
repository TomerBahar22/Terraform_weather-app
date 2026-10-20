# Detects the public IP of whichever network im on.
data "http" "my_ip" {
  url = "https://ipv4.icanhazip.com"
}

locals {
  my_ip = chomp(data.http.my_ip.response_body)
}

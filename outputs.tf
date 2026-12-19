
output "loadbalancer_dns" {
  description = "Application Load Balancer DNS"
  value       = aws_lb.lb.dns_name
}

output "autoscaling_group_name" {
  value = aws_autoscaling_group.web_ASG.name
}

output "launch_template_id" {
  value = aws_launch_template.web_LT.id
}

output "nat_gateway_ip" {
  value = aws_eip.nat_eip.public_ip
}

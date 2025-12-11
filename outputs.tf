output "private_ip" {
  value = aws_instance.public-server[*].private_ip
}

output "public_ip" {
  value = aws_instance.public-server[*].public_ip
}

output "instance_names" {
  value = aws_instance.public-server[*].tags.Name
}

output "alb_dns_name" {
  value = aws_lb.app_alb.dns_name
}

output "rds_endpoint" {
  value = aws_db_instance.mydb.endpoint
}

output "nat_eip" {
  description = "Elastic IP of the NAT Gateway"
  value       = aws_eip.nat_eip.public_ip
}
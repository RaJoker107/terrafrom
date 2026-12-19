
# --------------------------------
# VPC
# --------------------------------

resource "aws_vpc" "MY_VPC" {
  cidr_block           = var.cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "MY_VPC"
  }
}

# --------------------------------
# PUBLIC SUBNETS
# --------------------------------

resource "aws_subnet" "sub1" {
  vpc_id                  = aws_vpc.MY_VPC.id
  cidr_block              = "10.0.0.0/24"
  availability_zone       = "us-east-1a"
  map_public_ip_on_launch = true

  tags = {
    Name = "Public-Subnet-1"
  }
}

resource "aws_subnet" "sub2" {
  vpc_id                  = aws_vpc.MY_VPC.id
  cidr_block              = "10.0.1.0/24"
  availability_zone       = "us-east-1b"
  map_public_ip_on_launch = true

  tags = {
    Name = "Public-Subnet-2"
  }
}

# --------------------------------
# PRIVATE SUBNETS
# --------------------------------

resource "aws_subnet" "private1" {
  vpc_id                  = aws_vpc.MY_VPC.id
  cidr_block              = "10.0.2.0/24"
  availability_zone       = "us-east-1a"
  map_public_ip_on_launch = false

  tags = {
    Name = "Private-Subnet-1"
  }
}

resource "aws_subnet" "private2" {
  vpc_id                  = aws_vpc.MY_VPC.id
  cidr_block              = "10.0.3.0/24"
  availability_zone       = "us-east-1b"
  map_public_ip_on_launch = false

  tags = {
    Name = "Private-Subnet-2"
  }
}

# --------------------------------
# INTERNET GATEWAY
# --------------------------------

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.MY_VPC.id

  tags = {
    Name = "MY-IGW"
  }
}

# --------------------------------
# PUBLIC ROUTE TABLE
# --------------------------------

resource "aws_route_table" "public_RT" {
  vpc_id = aws_vpc.MY_VPC.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name = "Public-RT"
  }
}

resource "aws_route_table_association" "public_rta1" {
  subnet_id      = aws_subnet.sub1.id
  route_table_id = aws_route_table.public_RT.id
}

resource "aws_route_table_association" "public_rta2" {
  subnet_id      = aws_subnet.sub2.id
  route_table_id = aws_route_table.public_RT.id
}

# --------------------------------
# NAT GATEWAY
# --------------------------------

resource "aws_eip" "nat_eip" {
  domain = "vpc"

  tags = {
    Name = "NAT-EIP"
  }
}

resource "aws_nat_gateway" "nat" {
  allocation_id = aws_eip.nat_eip.id
  subnet_id     = aws_subnet.sub1.id

  depends_on = [aws_internet_gateway.igw]

  tags = {
    Name = "MY-NAT"
  }
}

# --------------------------------
# PRIVATE ROUTE TABLE
# --------------------------------

resource "aws_route_table" "private_RT" {
  vpc_id = aws_vpc.MY_VPC.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat.id
  }

  tags = {
    Name = "Private-RT"
  }
}

resource "aws_route_table_association" "private_rta1" {
  subnet_id      = aws_subnet.private1.id
  route_table_id = aws_route_table.private_RT.id
}

resource "aws_route_table_association" "private_rta2" {
  subnet_id      = aws_subnet.private2.id
  route_table_id = aws_route_table.private_RT.id
}

# --------------------------------
# ALB SECURITY GROUP
# --------------------------------

resource "aws_security_group" "ALB_SG" {
  name   = "ALB-SG"
  vpc_id = aws_vpc.MY_VPC.id

  ingress {
    description = "Allow HTTP from internet"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description     = "Allow HTTP to web servers"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.Web_SG.id]
  }

  tags = {
    Name = "ALB-SG"
  }
}

# --------------------------------
# EC2 SECURITY GROUP
# --------------------------------

resource "aws_security_group" "Web_SG" {
  name   = "Web-Server-SG"
  vpc_id = aws_vpc.MY_VPC.id

  ingress {
    description     = "HTTP only from ALB"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.ALB_SG.id]
  }

  egress {
    description = "Allow HTTP outbound"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Allow HTTPS outbound"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "Web-Server-SG"
  }
}

# --------------------------------
# APPLICATION LOAD BALANCER
# --------------------------------

resource "aws_lb" "lb" {
  name               = "MY-ALB"
  internal           = false
  load_balancer_type = "application"

  security_groups = [
    aws_security_group.ALB_SG.id
  ]

  subnets = [
    aws_subnet.sub1.id,
    aws_subnet.sub2.id
  ]

  tags = {
    Name = "MY-ALB"
  }
}

# --------------------------------
# TARGET GROUP
# --------------------------------

resource "aws_lb_target_group" "tg" {
  name     = "MY-TG"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.MY_VPC.id

  health_check {
    path                = "/"
    port                = "traffic-port"
    protocol            = "HTTP"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    interval            = 30
    timeout             = 5
    matcher             = "200"
  }

  tags = {
    Name = "MY-TG"
  }
}

# --------------------------------
# LAUNCH TEMPLATE
# --------------------------------

resource "aws_launch_template" "web_LT" {
  name_prefix   = "WebServer-LT-"
  image_id      = var.ami_id
  instance_type = "t2.micro"

  vpc_security_group_ids = [
    aws_security_group.Web_SG.id
  ]

  user_data = base64encode(file("${path.module}/userdata.sh"))

  tag_specifications {
    resource_type = "instance"

    tags = {
      Name = "ASG-WebServer"
    }
  }

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }
}

# --------------------------------
# AUTO SCALING GROUP
# --------------------------------

resource "aws_autoscaling_group" "web_ASG" {
  name = "MY-WEB-ASG"

  min_size         = 1
  desired_capacity = 1
  max_size         = 3

  vpc_zone_identifier = [
    aws_subnet.private1.id,
    aws_subnet.private2.id
  ]

  target_group_arns = [
    aws_lb_target_group.tg.arn
  ]

  health_check_type         = "ELB"
  health_check_grace_period  = 180
  wait_for_capacity_timeout  = "10m"

  launch_template {
    id      = aws_launch_template.web_LT.id
    version = "$Latest"
  }

  tag {
    key                 = "Name"
    value               = "ASG-WebServer"
    propagate_at_launch = true
  }
}

# --------------------------------
# AUTO SCALING POLICY
# --------------------------------

resource "aws_autoscaling_policy" "cpu_scaling" {
  name                   = "CPU-Target-Tracking"
  autoscaling_group_name = aws_autoscaling_group.web_ASG.name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }

    target_value = 50.0
  }
}

# --------------------------------
# ALB LISTENER
# --------------------------------

resource "aws_lb_listener" "listener" {
  load_balancer_arn = aws_lb.lb.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.tg.arn
  }
}

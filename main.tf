# imp note : terraform create resources as per below sequence line by line 

terraform {
  backend "s3" {
    bucket = "cloudwithaditya.space"
    key    = "terraform/state/infra.tfstate"
    region = "us-east-1"
  }
}

# creatng vpc
resource "aws_vpc" "myvpc" {
  cidr_block = "10.0.0.0/16"
  tags = {
    Name = "${var.project-name}-three-tier-vpc"  
  }
}

# -------------------- PRIVATE SUBNETS --------------------
resource "aws_subnet" "private" {
  vpc_id                  = aws_vpc.myvpc.id
  cidr_block              = "10.0.1.0/24"
  availability_zone       = "us-east-1a"
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.project-name}-private-subnet-1a"
  }
}

resource "aws_subnet" "private2" {
  vpc_id                  = aws_vpc.myvpc.id
  cidr_block              = "10.0.3.0/24"
  availability_zone       = "us-east-1b"
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.project-name}-private-subnet-1b"
  }
}

# -------------------- PUBLIC SUBNETS --------------------
resource "aws_subnet" "public1" {
  vpc_id                  = aws_vpc.myvpc.id
  cidr_block              = "10.0.2.0/24"
  availability_zone       = "us-east-1a"
  map_public_ip_on_launch = true

  tags = {
    Name = "${var.project-name}-public-subnet-1a"
  }
}

resource "aws_subnet" "public2" {
  vpc_id                  = aws_vpc.myvpc.id
  cidr_block              = "10.0.4.0/24"
  availability_zone       = "us-east-1b"
  map_public_ip_on_launch = true

  tags = {
    Name = "${var.project-name}-public-subnet-1b"
  }
}

# -------------------- INTERNET GATEWAY --------------------
resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.myvpc.id

  tags = {
    Name = "${var.project-name}-internet-gateway"
  }
}

# -------------------- ROUTE TABLES --------------------
# public route table
resource "aws_route_table" "public-rt" {
  vpc_id = aws_vpc.myvpc.id
  tags = { Name = "${var.project-name}-public-rt" }
}

resource "aws_route" "public-default-route" {
  route_table_id         = aws_route_table.public-rt.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.igw.id
}

resource "aws_route_table_association" "public_assoc1" {
  subnet_id      = aws_subnet.public1.id
  route_table_id = aws_route_table.public-rt.id
}

resource "aws_route_table_association" "public_assoc2" {
  subnet_id      = aws_subnet.public2.id
  route_table_id = aws_route_table.public-rt.id
}

# private route table (uses NAT gateway)
resource "aws_route_table" "private-rt" {
  vpc_id = aws_vpc.myvpc.id
  tags = { Name = "${var.project-name}-private-rt" }
}

resource "aws_route_table_association" "private_assoc1" {
  subnet_id      = aws_subnet.private.id
  route_table_id = aws_route_table.private-rt.id
}

resource "aws_route_table_association" "private_assoc2" {
  subnet_id      = aws_subnet.private2.id
  route_table_id = aws_route_table.private-rt.id
}

# -------------------- NAT GATEWAY --------------------
resource "aws_eip" "nat_eip" {
  depends_on = [aws_internet_gateway.igw]
  tags = { Name = "${var.project-name}-nat-eip" }
}

resource "aws_nat_gateway" "natgw" {
  allocation_id = aws_eip.nat_eip.id
  subnet_id     = aws_subnet.public1.id
  depends_on    = [aws_internet_gateway.igw]
  tags = { Name = "${var.project-name}-natgw" }
}

resource "aws_route" "private-to-nat" {
  route_table_id         = aws_route_table.private-rt.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.natgw.id
  depends_on             = [aws_nat_gateway.natgw]
}

# -------------------- SECURITY GROUPS --------------------
# App SG
resource "aws_security_group" "app_sg" {
  name        = "app-sg"
  vpc_id      = aws_vpc.myvpc.id
  description = "app servers - allow http from ALB, ssh from admin, mysql to DB if needed"

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.project-name}-app-sg" }
}

# ALB SG
resource "aws_security_group" "alb_sg" {
  name        = "alb-sg"
  vpc_id      = aws_vpc.myvpc.id
  description = "ALB security group - allows http from internet"

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.project-name}-alb-sg" }
}

# DB SG
resource "aws_security_group" "db_sg" {
  name        = "db-sg"
  vpc_id      = aws_vpc.myvpc.id
  description = "DB SG - allow mysql from app servers only"

  ingress {
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.app_sg.id]
  }

  ingress {
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.app_sg.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.project-name}-db-sg" }
}

# -------------------- APPLICATION INSTANCE --------------------
resource "aws_instance" "public-server" {
  subnet_id               = aws_subnet.private.id           
  ami                     = "ami-068c0051b15cdb816"
  instance_type           = "t2.nano"
  key_name                = aws_key_pair.adi_keypair.key_name
  vpc_security_group_ids  = [aws_security_group.app_sg.id]

  tags = { Name = "${var.project-name}-public-server" }
  depends_on = [ aws_security_group.app_sg ]
}

# -------------------- APPLICATION LOAD BALANCER --------------------
resource "aws_lb" "app_alb" {
  name               = "${var.project-name}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb_sg.id]
  subnets            = [aws_subnet.public1.id, aws_subnet.public2.id]

  tags = { Name = "${var.project-name}-alb" }
}

resource "aws_lb_target_group" "app_tg" {
  name        = "${var.project-name}-tg"
  port        = 80
  protocol    = "HTTP"
  vpc_id      = aws_vpc.myvpc.id
  target_type = "instance"

  health_check {
    path                = "/"
    interval            = 30
    healthy_threshold   = 2
    unhealthy_threshold = 2
    matcher             = "200-399"
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.app_alb.arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app_tg.arn
  }
}

resource "aws_lb_target_group_attachment" "app_attachment" {
  target_group_arn = aws_lb_target_group.app_tg.arn
  target_id        = aws_instance.public-server.id
  port             = 80
  depends_on       = [aws_lb_listener.http]
}

# -------------------- RDS MySQL --------------------
resource "aws_db_subnet_group" "db_subnet_group" {
  name       = "${var.project-name}-db-subnet-group"
  subnet_ids = [aws_subnet.private.id, aws_subnet.private2.id]

  tags = { Name = "${var.project-name}-db-subnet-group" }
}

resource "aws_db_instance" "mydb" {
  identifier             = "${var.project-name}-db"
  allocated_storage      = 20
  engine                 = "mysql"
  engine_version         = "8.0"
  instance_class         = "db.t3.micro"
  db_name                = "cwadb"
  username               = "admin"
  password               = "ChangeMe123!"   
  skip_final_snapshot    = true
  publicly_accessible    = false
  vpc_security_group_ids = [aws_security_group.db_sg.id]
  db_subnet_group_name   = aws_db_subnet_group.db_subnet_group.name

  tags = { Name = "${var.project-name}-rds" }

  depends_on = [aws_db_subnet_group.db_subnet_group]
}

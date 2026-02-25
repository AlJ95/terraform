provider "aws" {
    region = "us-east-2"
}

variable server_port {
  type        = number
  default     = 8080
  description = "Server Port for Instance"
}

data "aws_vpc" "default" {
    default = true
}

data "aws_subnets" "default" {
    filter {
        name = "vpc-id"
        values = [data.aws_vpc.default.id]
    }
}

resource "aws_lb" "Beispiel_Load_Balancer" {
    name = "Terraform-ASG-Beispiel-LB"
    load_balancer_type = "application"
    subnets = data.aws_subnets.default.ids
    security_groups = [aws_security_group.alb.id]
}

resource "aws_lb_listener" "Beispiel_Listener" {
    load_balancer_arn = aws_lb.Beispiel_Load_Balancer.arn
    port = 80
    protocol = "HTTP"

    default_action {
        type = "fixed-response"
        fixed_response {
            content_type = "text/plain"
            message_body = "404: page not found"
            status_code = 404
        }
    }
}

resource "aws_lb_target_group" "Beispiel_Target_Group" {
    name = "Terraform-ASG-Beispiel-TG"
    port = var.server_port
    protocol = "HTTP"
    vpc_id = data.aws_vpc.default.id

    health_check {
        path = "/"
        protocol = "HTTP"
        matcher = "200"
        interval = 15
        timeout = 3
        healthy_threshold = 2
        unhealthy_threshold = 2
    }
}

resource "aws_lb_listener_rule" "Beispiel_Listener_Rule" {
    listener_arn = aws_lb_listener.Beispiel_Listener.arn
    priority = 100

    action {
        type = "forward"
        target_group_arn = aws_lb_target_group.Beispiel_Target_Group.arn
    }

    condition {
        path_pattern {
            values = ["*"]
        }
    }
}

resource "aws_autoscaling_group" "Beispiel" {
    launch_template {
        id      = aws_launch_template.Beispiel.id
        version = "$Latest"
    }
    vpc_zone_identifier = data.aws_subnets.default.ids

    target_group_arns = [aws_lb_target_group.Beispiel_Target_Group.arn]
    health_check_type = "ELB"

    min_size = 2
    max_size = 4

    tag {
        key = "Name"
        value = "Terraform-ASG-Beispiel"
        propagate_at_launch = true
    }
}

resource "aws_launch_template" "Beispiel" {
  name_prefix   = "terraform-asg-beispiel-"
  image_id      = "ami-0fb653ca2d3203ac1"
  instance_type = "t3.micro"

  vpc_security_group_ids = [aws_security_group.example.id]

  user_data = base64encode(<<-EOF
              #!/bin/bash
              echo "Hello, World!" > index.html
              nohup busybox httpd -f -p ${var.server_port} &
              EOF
  )
}

resource "aws_security_group" "example" {
  name        = "Terraform Beispiel SG"
  description = "Allow HTTP traffic"

  ingress {
    from_port   = var.server_port
    to_port     = var.server_port
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group" "alb" {
    name        = "Terraform ALB SG"
    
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
}

output public_ip {
  value       = aws_lb.Beispiel_Load_Balancer.dns_name
  sensitive   = false
  description = "Public IP of deployed server"
  depends_on  = [aws_lb.Beispiel_Load_Balancer]
}

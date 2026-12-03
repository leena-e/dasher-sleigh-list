# =====================================================================
# Mission 1 environment, consolidated: ECR, ECS Fargate, ALB
# (from ../ecr.tf, cluster.tf, network.tf, loadbalancer.tf, targets.tf,
#  task.tf, service.tf)
# =====================================================================

# ---- Network: reuse the default VPC and its default subnets (lookup only) ----
data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }

  filter {
    name   = "default-for-az"
    values = ["true"]
  }
}

# ---- Image repository ----
resource "aws_ecr_repository" "app" {
  name         = "${var.team}-sleigh-list${var.name_suffix}"
  force_delete = true # lets "terraform destroy" remove the repo even if it holds images
}

# ---- Cluster ----
resource "aws_ecs_cluster" "main" {
  name = "${var.team}-cluster${var.name_suffix}"
}

# ---- Security groups ----
resource "aws_security_group" "alb" {
  name        = "${var.team}-alb-sg${var.name_suffix}"
  description = "Allow HTTP from the internet to the load balancer"
  vpc_id      = data.aws_vpc.default.id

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

resource "aws_security_group" "tasks" {
  name        = "${var.team}-tasks-sg${var.name_suffix}"
  description = "Allow port 3000 from the load balancer only"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    from_port       = var.container_port
    to_port         = var.container_port
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# ---- Load balancer, target group, listener ----
resource "aws_lb" "app" {
  name               = "${var.team}-alb${var.name_suffix}"
  load_balancer_type = "application"
  subnets            = data.aws_subnets.default.ids
  security_groups    = [aws_security_group.alb.id]
}

resource "aws_lb_target_group" "app" {
  name                 = "${var.team}-tg${var.name_suffix}"
  port                 = var.container_port
  protocol             = "HTTP"
  target_type          = "ip" # Fargate tasks register by IP
  vpc_id               = data.aws_vpc.default.id
  deregistration_delay = 15

  health_check {
    path              = "/health"
    matcher           = "200"
    interval          = 15
    healthy_threshold = 2
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.app.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}

# ---- Task execution role: lets ECS pull from ECR and write logs ----
data "aws_iam_policy_document" "ecs_tasks_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "task_execution" {
  name               = "${var.team}-task-execution-role${var.name_suffix}"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_assume.json
}

resource "aws_iam_role_policy_attachment" "task_execution" {
  role       = aws_iam_role.task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_cloudwatch_log_group" "app" {
  name              = "/ecs/${var.team}-sleigh-list${var.name_suffix}"
  retention_in_days = 7
}

# ---- Task definition ----
# CodePipeline registers new revisions (new image tag) on every push; this
# resource is only the starting recipe.
resource "aws_ecs_task_definition" "app" {
  family                   = "${var.team}-sleigh-list${var.name_suffix}"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.task_execution.arn

  # Matches the x86_64 CodeBuild image. (The workshop is arm64: an image built
  # and pushed from there by hand would not start on this task definition.)
  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([
    {
      name      = "sleigh-list"
      image     = "${aws_ecr_repository.app.repository_url}:latest"
      essential = true
      portMappings = [
        { containerPort = var.container_port, protocol = "tcp" }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.app.name
          "awslogs-region"        = var.region
          "awslogs-stream-prefix" = "elf"
        }
      }
    }
  ])
}

# ---- Service ----
resource "aws_ecs_service" "app" {
  name            = "${var.team}-service${var.name_suffix}"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.app.arn
  launch_type     = "FARGATE"
  desired_count   = var.desired_count

  network_configuration {
    subnets          = data.aws_subnets.default.ids
    assign_public_ip = true # needed to pull the image from ECR without NAT
    security_groups  = [aws_security_group.tasks.id]
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.app.arn
    container_name   = "sleigh-list"
    container_port   = var.container_port
  }

  # The pipeline points the service at a new task definition revision on every
  # deploy. Without this, "terraform apply" would roll the app back.
  lifecycle {
    ignore_changes = [task_definition]
  }

  depends_on = [aws_lb_listener.http]
}

# ---- Outputs ----
output "ecr_repository_url" {
  value = aws_ecr_repository.app.repository_url
}

output "app_url" {
  value = "http://${aws_lb.app.dns_name}"
}


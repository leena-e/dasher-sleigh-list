locals {
  build_project_name = "${var.team}-build${var.name_suffix}"
  pipeline_name      = "${var.team}-pipeline${var.name_suffix}"
}

resource "aws_codeconnections_connection" "github" {
  name          = "${var.team}-github${var.name_suffix}"
  provider_type = "GitHub"
}

resource "aws_s3_bucket" "artifacts" {
  bucket        = "${var.team}-artifacts-${var.account_id}${var.name_suffix}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "artifacts" {
  bucket                  = aws_s3_bucket.artifacts.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ---- CodePipeline service role ----
resource "aws_iam_role" "codepipeline" {
  name = "AWSCodePipelineServiceRole-${var.region}-${local.pipeline_name}"

  # Terraform's "jsonencode" function converts a
  # Terraform expression result to valid JSON syntax.
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Sid    = ""
        Principal = {
          Service = "codepipeline.amazonaws.com"
        }
      },
    ]
  })

  tags = {
    tag-key = "tag-value"
  }
}

# Replaces the console-created policies from goal 6, which were scoped to the
# console-built connection, build project and artifact bucket.
resource "aws_iam_role_policy" "codepipeline_policy" {
  name = "${local.pipeline_name}-policy"
  role = aws_iam_role.codepipeline.id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        # Source stage: read the repo through the GitHub connection
        Effect   = "Allow"
        Action   = "codeconnections:UseConnection"
        Resource = aws_codeconnections_connection.github.arn
      },
      {
        # Pipeline artifacts (SourceArtifact, BuildArtifact)
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:GetObjectVersion",
          "s3:PutObject"
        ]
        Resource = "${aws_s3_bucket.artifacts.arn}/*"
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetBucketLocation",
          "s3:GetBucketVersioning"
        ]
        Resource = aws_s3_bucket.artifacts.arn
      },
      {
        # Build stage: start the build and wait for it
        Effect = "Allow"
        Action = [
          "codebuild:StartBuild",
          "codebuild:BatchGetBuilds"
        ]
        Resource = aws_codebuild_project.dasher-build-tf.arn
      },
      {
        # Deploy stage: register a new task definition revision.
        # These actions do not support resource-level permissions.
        Effect = "Allow"
        Action = [
          "ecs:DescribeTaskDefinition",
          "ecs:RegisterTaskDefinition",
          "ecs:TagResource",
          "ecs:ListTasks",
          "ecs:DescribeTasks"
        ]
        Resource = "*"
      },
      {
        # Deploy stage: point the service at the new revision
        Effect = "Allow"
        Action = [
          "ecs:DescribeServices",
          "ecs:UpdateService"
        ]
        Resource = aws_ecs_service.app.arn
      },
      {
        # The new task definition revision uses the task execution role
        Effect   = "Allow"
        Action   = "iam:PassRole"
        Resource = aws_iam_role.task_execution.arn
        Condition = {
          StringEquals = {
            "iam:PassedToService" = "ecs-tasks.amazonaws.com"
          }
        }
      }
    ]
  })
}

# ---- CodeBuild service role ----
resource "aws_iam_role" "codebuild" {
  name = "${var.team}-codebuild-role${var.name_suffix}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = "sts:AssumeRole"
      Principal = {
        Service = "codebuild.amazonaws.com"
      }
    }]
  })
}

# CI/CD field guide, step 4: lets the build sign in to ECR and push.
resource "aws_iam_role_policy_attachment" "codebuild_ecr" {
  role       = aws_iam_role.codebuild.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPowerUser"
}

# What the console's CodeBuildBasePolicy gave the role in goal 6 ("write logs
# and fetch the source"), pointed at the Terraform-built log group and bucket.
resource "aws_iam_role_policy" "codebuild_base" {
  name = "${local.build_project_name}-base-policy"
  role = aws_iam_role.codebuild.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # Default CodeBuild log group: /aws/codebuild/<project name>
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = [
          "arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/codebuild/${local.build_project_name}",
          "arn:aws:logs:${var.region}:${var.account_id}:log-group:/aws/codebuild/${local.build_project_name}:*"
        ]
      },
      {
        # Download SourceArtifact, upload BuildArtifact (imagedefinitions.json)
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:GetObjectVersion",
          "s3:PutObject"
        ]
        Resource = "${aws_s3_bucket.artifacts.arn}/*"
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetBucketAcl",
          "s3:GetBucketLocation"
        ]
        Resource = aws_s3_bucket.artifacts.arn
      },
      {
          # Allow CodeBuild to discover the EKS cluster for kubectl
          Effect = "Allow"
          Action = [
            "eks:DescribeCluster"
          ]
          Resource = "arn:aws:eks:${var.region}:${var.account_id}:cluster/dasher-eks"
      }
    ]
  })
}

# ---- CodeBuild project ----
resource "aws_codebuild_project" "dasher-build-tf" {
  name         = local.build_project_name
  description  = "codebuild_project"
  service_role = aws_iam_role.codebuild.arn

  artifacts {
    type = "CODEPIPELINE"
  }

  environment {
    compute_type                = "BUILD_GENERAL1_SMALL"
    image                       = "aws/codebuild/amazonlinux-x86_64-standard:6.0"
    type                        = "LINUX_CONTAINER"
    image_pull_credentials_type = "CODEBUILD"
    host_kernel                 = "LINUX_KERNEL_6"
    privileged_mode             = true # without it, docker build cannot run

    environment_variable {
      name  = "AWS_ACCOUNT_ID"
      value = var.account_id
    }

    environment_variable {
      name  = "IMAGE_REPO_NAME"
      value = aws_ecr_repository.app.name
    }

    # Must equal the container name in aws_ecs_task_definition.app (ecs.tf)
    environment_variable {
      name  = "CONTAINER_NAME"
      value = "sleigh-list"
    }
  }

  source {
    type      = "CODEPIPELINE"
    buildspec = "buildspec.yml"
  }
}

# ---- Pipeline: Source -> Build -> Deploy ----
resource "aws_codepipeline" "codepipeline" {
  name     = local.pipeline_name
  role_arn = aws_iam_role.codepipeline.arn

  artifact_store {
    location = aws_s3_bucket.artifacts.bucket
    type     = "S3"
  }

  stage {
    name = "Source"

    action {
      name             = "Source"
      category         = "Source"
      owner            = "AWS"
      provider         = "CodeStarSourceConnection"
      version          = "1"
      output_artifacts = ["SourceArtifact"]

      # DetectChanges defaults to true: every push starts the pipeline.
      configuration = {
        ConnectionArn    = aws_codeconnections_connection.github.arn
        FullRepositoryId = "${var.github_owner}/${var.github_repo}"
        BranchName       = var.github_branch
      }
    }
  }

  stage {
    name = "Build"

    action {
      name             = "Build"
      category         = "Build"
      owner            = "AWS"
      provider         = "CodeBuild"
      input_artifacts  = ["SourceArtifact"]
      output_artifacts = ["BuildArtifact"]
      version          = "1"

      configuration = {
        ProjectName = aws_codebuild_project.dasher-build-tf.name
      }
    }
  }

  stage {
    name = "Deploy"

    action {
      name            = "Deploy"
      category        = "Deploy"
      owner           = "AWS"
      provider        = "ECS"
      input_artifacts = ["BuildArtifact"]
      version         = "1"

      configuration = {
        ClusterName = aws_ecs_cluster.main.name
        ServiceName = aws_ecs_service.app.name
        FileName    = "imagedefinitions.json"
      }
    }
  }

  # The pipeline starts a run as soon as it is created; make sure both roles
  # already have their permissions when that happens.
  depends_on = [
    aws_iam_role_policy.codepipeline_policy,
    aws_iam_role_policy.codebuild_base,
    aws_iam_role_policy_attachment.codebuild_ecr,
  ]
}

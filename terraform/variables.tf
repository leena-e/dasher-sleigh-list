variable "team" {
  description = "Team name. Prefixed to every resource name so teams never collide."
  type        = string
}

variable "region" {
  description = "AWS region for every resource."
  type        = string
  default     = "us-west-2"
}

variable "github_owner" {
  description = "GitHub user or organization that owns the team repository."
  type        = string
}

variable "github_repo" {
  description = "Name of the team's GitHub repository (without the owner)."
  type        = string
}

variable "github_branch" {
  description = "Branch that triggers the pipeline."
  type        = string
  default     = "main"
}

variable "desired_count" {
  description = "Number of Fargate tasks the ECS service keeps running."
  type        = number
  default     = 3
}

variable "name_suffix" {
  description = "Appended to every resource name so Terraform-built resources never collide with the console-built ones from goals 2-6 (which are kept)."
  type        = string
  default     = "-tf"
}

variable "account_id" {
  type = string
}

variable "container_port" {
  type = number
  default = 3000
}


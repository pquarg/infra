variable "cluster_name" {
  description = "Explicit existing foundation cluster for this environment."
  type        = string
  default     = "deployment-project-prod"
  validation {
    condition     = var.cluster_name == "deployment-project-prod"
    error_message = "This backend/account owns only deployment-project-prod."
  }
}

data "aws_eks_cluster" "selected" {
  name = var.cluster_name
}

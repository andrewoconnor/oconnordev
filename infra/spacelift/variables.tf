variable "enable_github_repository_config" {
  description = "Enable the GitHub repository configuration stack only after its App-auth context is populated."
  type        = bool
  default     = false
}

variable "enable_drumroll_apply" {
  description = "Attach the Drumroll writer only after PRODUCTION has provisioned and verified its trust."
  type        = bool
  default     = false
}

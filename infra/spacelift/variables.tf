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

variable "enable_resume_apply" {
  description = "Attach the resume writer only after a successful tracked refresh with the dedicated reader."
  type        = bool
  default     = false
}

variable "enable_production_apply" {
  description = "Attach the PRODUCTION writer only after a successful tracked refresh with the dedicated reader."
  type        = bool
  default     = false
}

variable "enable_security_apply" {
  description = "Attach the SECURITY writer only after a successful tracked refresh with the dedicated reader."
  type        = bool
  default     = false
}

variable "enable_tools_apply" {
  description = "Attach the TOOLS writer only after a successful tracked refresh with the dedicated reader."
  type        = bool
  default     = false
}

variable "enable_general_apply" {
  description = "Attach the GENERAL writer only after a successful tracked refresh with the dedicated reader."
  type        = bool
  default     = false
}

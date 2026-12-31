variable "tools_trust" {
  type = object({
    account_id        = string
    read_external_id  = string
    write_external_id = string
  })
  nullable = false

  validation {
    condition = try(
      var.tools_trust.account_id == "324880187172" &&
      regex("^andrewoconnor@([0-9A-HJKMNP-TV-Z]{26})@oconnordev-tools@read$", var.tools_trust.read_external_id)[0] !=
      regex("^andrewoconnor@([0-9A-HJKMNP-TV-Z]{26})@oconnordev-tools@write$", var.tools_trust.write_external_id)[0],
      false
    )
    error_message = "Require distinct TOOLS read and write integrations from the Spacelift service account."
  }
}

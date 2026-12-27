# Basic example for deploying azure-ad-diff-checker with Terraform

terraform {
  required_version = ">= 1.6.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.16"
    }
    azapi = {
      source  = "azure/azapi"
      version = "~> 2.0"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }
  }
}

provider "azurerm" {
  features {}
}

provider "azapi" {}

provider "azuread" {}

variable "teams_group_id" {
  description = "Microsoft Teams Team (Group) ID."
  type        = string
}

variable "teams_channel_id" {
  description = "Microsoft Teams Channel ID."
  type        = string
}

variable "teams_mention_user_upns" {
  description = "User UPNs to @mention in Teams notifications."
  type        = list(string)
  default     = []
}

variable "budget_alert_emails" {
  description = "Email addresses for monthly budget alerts."
  type        = list(string)
  default     = []
}

module "entra_id_diff_checker" {
  source = "github.com/kheiakiyama/azure-ad-diff-checker//terraform?ref=v2.0.1"

  name_prefix         = "entra-diff"
  resource_group_name = "rg-entra-diff-checker"
  location            = "japaneast"

  # Run daily at 09:00 JST (00:00 UTC)
  timer_schedule               = "0 0 0 * * *"
  detect_include_guests        = true
  detect_added                 = true
  detect_removed               = true
  detect_account_status_change = true
  max_items_per_category       = 20

  # Teams notification settings
  teams_group_id          = var.teams_group_id
  teams_channel_id        = var.teams_channel_id
  teams_mention_user_upns = var.teams_mention_user_upns

  # IAM & Cost protection
  grant_graph_permissions = false
  enable_budget_alert     = true
  monthly_budget_amount   = 100
  budget_alert_emails     = var.budget_alert_emails

  tags = {
    managed_by = "terraform"
  }
}

output "function_app_name" {
  value = module.entra_id_diff_checker.function_app_name
}

output "function_app_principal_id" {
  value = module.entra_id_diff_checker.function_app_principal_id
}

output "teams_api_connection_id" {
  value = module.entra_id_diff_checker.teams_api_connection_id
}

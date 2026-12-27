# ------------------------------------------------------------------------------
# Azure RBAC for Function App Managed Identity (Secretless)
# ------------------------------------------------------------------------------

resource "azurerm_role_assignment" "func_storage_blob_contributor" {
  scope                = azurerm_storage_account.this.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_function_app_flex_consumption.this.identity[0].principal_id
}

resource "azurerm_role_assignment" "func_eventgrid_sender" {
  scope                = azurerm_eventgrid_topic.this.id
  role_definition_name = "EventGrid Data Sender"
  principal_id         = azurerm_function_app_flex_consumption.this.identity[0].principal_id
}

# ------------------------------------------------------------------------------
# Microsoft Graph API Application Permission: User.Read.All (Optional)
# ------------------------------------------------------------------------------

data "azuread_application_published_app_ids" "well_known" {
  count = var.grant_graph_permissions ? 1 : 0
}

data "azuread_service_principal" "msgraph" {
  count     = var.grant_graph_permissions ? 1 : 0
  client_id = data.azuread_application_published_app_ids.well_known[0].result["MicrosoftGraph"]
}

resource "azuread_app_role_assignment" "func_graph_user_read_all" {
  count               = var.grant_graph_permissions ? 1 : 0
  app_role_id         = data.azuread_service_principal.msgraph[0].app_role_ids["User.Read.All"]
  principal_object_id = azurerm_function_app_flex_consumption.this.identity[0].principal_id
  resource_object_id  = data.azuread_service_principal.msgraph[0].object_id
}

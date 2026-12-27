output "resource_group_name" {
  description = "Name of the Resource Group."
  value       = local.resource_group_name
}

output "function_app_name" {
  description = "Name of the Azure Function App (Flex Consumption)."
  value       = azurerm_function_app_flex_consumption.this.name
}

output "function_app_principal_id" {
  description = "Managed Identity Principal ID of the Function App (use this to grant User.Read.All manually if grant_graph_permissions = false)."
  value       = azurerm_function_app_flex_consumption.this.identity[0].principal_id
}

output "storage_account_name" {
  description = "Name of the Storage Account storing user snapshots and function packages."
  value       = azurerm_storage_account.this.name
}

output "eventgrid_topic_endpoint" {
  description = "Endpoint URL of the Event Grid Custom Topic."
  value       = azurerm_eventgrid_topic.this.endpoint
}

output "logic_app_id" {
  description = "Resource ID of the Teams notifier Logic App."
  value       = azapi_resource.logic_app.id
}

output "teams_api_connection_id" {
  description = "Resource ID of the Teams API Connection. Authorize once in Azure Portal after first apply."
  value       = azapi_resource.teams_connection.id
}

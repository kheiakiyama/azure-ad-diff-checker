export interface EntraUser {
  id: string;
  displayName: string | null;
  userPrincipalName: string;
  mail: string | null;
  userType: string | null;
  accountEnabled: boolean | null;
  department: string | null;
  jobTitle: string | null;
  createdDateTime: string | null;
}

export interface UserSnapshot {
  version: 1;
  capturedAt: string;
  tenantId: string;
  users: EntraUser[];
}

export interface DetectionOptions {
  includeGuests: boolean;
  detectAdded: boolean;
  detectRemoved: boolean;
  detectAccountStatusChange: boolean;
  maxItemsPerCategory: number;
}

export interface DiffSummary {
  totalUsers: number;
  addedCount: number;
  removedCount: number;
  enabledCount: number;
  disabledCount: number;
  truncated: boolean;
}

export interface UserDiffEventData {
  tenantId: string;
  checkedAt: string;
  summary: DiffSummary;
  added: EntraUser[];
  removed: EntraUser[];
  enabled: EntraUser[];
  disabled: EntraUser[];
}

export interface DiffComputationResult {
  hasChanges: boolean;
  eventData: UserDiffEventData;
}

export interface AppConfig {
  snapshotStorageAccountName: string;
  snapshotContainerName: string;
  snapshotBlobName: string;
  eventGridTopicEndpoint: string;
  eventGridEventType: string;
  eventGridEventSource: string;
  tenantId: string;
  detectionOptions: DetectionOptions;
}

import {
  DetectionOptions,
  DiffComputationResult,
  EntraUser,
} from "../types";

function isGuest(user: EntraUser): boolean {
  return (user.userType ?? "").toLowerCase() === "guest";
}

function filterUsersByScope(
  users: EntraUser[],
  options: DetectionOptions
): EntraUser[] {
  if (options.includeGuests) {
    return users;
  }
  return users.filter((u) => !isGuest(u));
}

function sortUsers(users: EntraUser[]): EntraUser[] {
  return [...users].sort((a, b) => {
    const nameA = (a.displayName ?? a.userPrincipalName).toLowerCase();
    const nameB = (b.displayName ?? b.userPrincipalName).toLowerCase();
    if (nameA !== nameB) {
      return nameA.localeCompare(nameB);
    }
    return a.userPrincipalName
      .toLowerCase()
      .localeCompare(b.userPrincipalName.toLowerCase());
  });
}

export function computeUserDiff(
  previousUsers: EntraUser[],
  currentUsers: EntraUser[],
  options: DetectionOptions,
  metadata: { tenantId: string; checkedAt: string }
): DiffComputationResult {
  const prevScoped = filterUsersByScope(previousUsers, options);
  const currScoped = filterUsersByScope(currentUsers, options);

  const prevMap = new Map<string, EntraUser>(prevScoped.map((u) => [u.id, u]));
  const currMap = new Map<string, EntraUser>(currScoped.map((u) => [u.id, u]));

  const addedAll: EntraUser[] = [];
  const removedAll: EntraUser[] = [];
  const enabledAll: EntraUser[] = [];
  const disabledAll: EntraUser[] = [];

  for (const [id, curr] of currMap.entries()) {
    const prev = prevMap.get(id);
    if (!prev) {
      if (options.detectAdded) {
        addedAll.push(curr);
      }
      continue;
    }

    if (options.detectAccountStatusChange) {
      if (prev.accountEnabled === false && curr.accountEnabled === true) {
        enabledAll.push(curr);
      } else if (prev.accountEnabled === true && curr.accountEnabled === false) {
        disabledAll.push(curr);
      }
    }
  }

  if (options.detectRemoved) {
    for (const [id, prev] of prevMap.entries()) {
      if (!currMap.has(id)) {
        removedAll.push(prev);
      }
    }
  }

  const sortedAdded = sortUsers(addedAll);
  const sortedRemoved = sortUsers(removedAll);
  const sortedEnabled = sortUsers(enabledAll);
  const sortedDisabled = sortUsers(disabledAll);

  const max = options.maxItemsPerCategory;
  const truncated =
    sortedAdded.length > max ||
    sortedRemoved.length > max ||
    sortedEnabled.length > max ||
    sortedDisabled.length > max;

  const hasChanges =
    sortedAdded.length > 0 ||
    sortedRemoved.length > 0 ||
    sortedEnabled.length > 0 ||
    sortedDisabled.length > 0;

  return {
    hasChanges,
    eventData: {
      tenantId: metadata.tenantId,
      checkedAt: metadata.checkedAt,
      summary: {
        totalUsers: currScoped.length,
        addedCount: sortedAdded.length,
        removedCount: sortedRemoved.length,
        enabledCount: sortedEnabled.length,
        disabledCount: sortedDisabled.length,
        truncated,
      },
      added: sortedAdded.slice(0, max),
      removed: sortedRemoved.slice(0, max),
      enabled: sortedEnabled.slice(0, max),
      disabled: sortedDisabled.slice(0, max),
    },
  };
}

import { describe, expect, it } from "vitest";
import { computeUserDiff } from "../src/services/diffEngine";
import { DetectionOptions, EntraUser } from "../src/types";

function makeUser(overrides: Partial<EntraUser> & { id: string }): EntraUser {
  return {
    displayName: `User ${overrides.id}`,
    userPrincipalName: `user-${overrides.id}@example.com`,
    mail: `user-${overrides.id}@example.com`,
    userType: "Member",
    accountEnabled: true,
    department: "Engineering",
    jobTitle: "Engineer",
    createdDateTime: "2026-01-01T00:00:00Z",
    ...overrides,
  };
}

const defaultOptions: DetectionOptions = {
  includeGuests: true,
  detectAdded: true,
  detectRemoved: true,
  detectAccountStatusChange: true,
  maxItemsPerCategory: 20,
};

const metadata = {
  tenantId: "tenant-123",
  checkedAt: "2026-12-27T00:00:00Z",
};

describe("computeUserDiff", () => {
  it("detects added, removed, enabled, and disabled users including guests", () => {
    const prev = [
      makeUser({ id: "u1", accountEnabled: true }),
      makeUser({ id: "u2", accountEnabled: true }), // will be removed
      makeUser({ id: "u3", accountEnabled: false }), // will be enabled
      makeUser({ id: "u4", accountEnabled: true, userType: "Guest" }), // will be disabled
    ];
    const curr = [
      makeUser({ id: "u1", accountEnabled: true }),
      makeUser({ id: "u3", accountEnabled: true }),
      makeUser({ id: "u4", accountEnabled: false, userType: "Guest" }),
      makeUser({ id: "u5", accountEnabled: true, userType: "Guest" }), // added guest
    ];

    const result = computeUserDiff(prev, curr, defaultOptions, metadata);

    expect(result.hasChanges).toBe(true);
    expect(result.eventData.summary).toEqual({
      totalUsers: 4,
      addedCount: 1,
      removedCount: 1,
      enabledCount: 1,
      disabledCount: 1,
      truncated: false,
    });
    expect(result.eventData.added.map((u) => u.id)).toEqual(["u5"]);
    expect(result.eventData.removed.map((u) => u.id)).toEqual(["u2"]);
    expect(result.eventData.enabled.map((u) => u.id)).toEqual(["u3"]);
    expect(result.eventData.disabled.map((u) => u.id)).toEqual(["u4"]);
  });

  it("excludes guests when includeGuests is false", () => {
    const prev = [
      makeUser({ id: "m1", userType: "Member" }),
      makeUser({ id: "g1", userType: "Guest" }),
    ];
    const curr = [
      makeUser({ id: "m1", userType: "Member" }),
      makeUser({ id: "g2", userType: "Guest" }),
    ];

    const result = computeUserDiff(
      prev,
      curr,
      { ...defaultOptions, includeGuests: false },
      metadata
    );

    expect(result.hasChanges).toBe(false);
    expect(result.eventData.summary.totalUsers).toBe(1);
    expect(result.eventData.added).toHaveLength(0);
    expect(result.eventData.removed).toHaveLength(0);
  });

  it("respects individual detection toggles", () => {
    const prev = [
      makeUser({ id: "u1", accountEnabled: true }),
      makeUser({ id: "u2", accountEnabled: false }),
    ];
    const curr = [
      makeUser({ id: "u2", accountEnabled: true }),
      makeUser({ id: "u3", accountEnabled: true }),
    ];

    const result = computeUserDiff(
      prev,
      curr,
      {
        ...defaultOptions,
        detectAdded: false,
        detectRemoved: false,
        detectAccountStatusChange: true,
      },
      metadata
    );

    expect(result.hasChanges).toBe(true);
    expect(result.eventData.added).toHaveLength(0);
    expect(result.eventData.removed).toHaveLength(0);
    expect(result.eventData.enabled.map((u) => u.id)).toEqual(["u2"]);
  });

  it("truncates items per category when exceeding maxItemsPerCategory", () => {
    const curr = [
      makeUser({ id: "u3", displayName: "Charlie" }),
      makeUser({ id: "u1", displayName: "Alice" }),
      makeUser({ id: "u2", displayName: "Bob" }),
    ];

    const result = computeUserDiff(
      [],
      curr,
      { ...defaultOptions, maxItemsPerCategory: 2 },
      metadata
    );

    expect(result.hasChanges).toBe(true);
    expect(result.eventData.summary.addedCount).toBe(3);
    expect(result.eventData.summary.truncated).toBe(true);
    expect(result.eventData.added.map((u) => u.displayName)).toEqual([
      "Alice",
      "Bob",
    ]);
  });
});

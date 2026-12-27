import { describe, expect, it, vi } from "vitest";
import { GraphUserClient } from "../src/services/graphClient";

describe("GraphUserClient", () => {
  const credential = {
    getToken: vi.fn().mockResolvedValue({
      token: "mock-token",
      expiresOnTimestamp: Date.now() + 3600_000,
    }),
  };

  it("follows @odata.nextLink pagination and normalizes user metadata", async () => {
    const fetchMock = vi
      .fn<typeof fetch>()
      .mockResolvedValueOnce(
        new Response(
          JSON.stringify({
            value: [
              {
                id: "1",
                displayName: "Alice",
                userPrincipalName: "alice@example.com",
                userType: "Member",
                accountEnabled: true,
              },
            ],
            "@odata.nextLink": "https://graph.microsoft.com/v1.0/users?page=2",
          }),
          { status: 200 }
        )
      )
      .mockResolvedValueOnce(
        new Response(
          JSON.stringify({
            value: [
              {
                id: "2",
                displayName: "Bob",
                userPrincipalName: "bob@example.com",
                mail: "bob@example.com",
                userType: "Guest",
                accountEnabled: false,
                department: "External",
                jobTitle: "Partner",
                createdDateTime: "2026-12-01T00:00:00Z",
              },
            ],
          }),
          { status: 200 }
        )
      );

    const client = new GraphUserClient(credential, fetchMock);
    const users = await client.listUsers();

    expect(fetchMock).toHaveBeenCalledTimes(2);
    expect(users).toHaveLength(2);
    expect(users[0]).toEqual({
      id: "1",
      displayName: "Alice",
      userPrincipalName: "alice@example.com",
      mail: null,
      userType: "Member",
      accountEnabled: true,
      department: null,
      jobTitle: null,
      createdDateTime: null,
    });
    expect(users[1].department).toBe("External");
  });

  it("retries on 429 Too Many Requests with Retry-After header", async () => {
    const fetchMock = vi
      .fn<typeof fetch>()
      .mockResolvedValueOnce(
        new Response("rate limited", {
          status: 429,
          headers: { "Retry-After": "0" },
        })
      )
      .mockResolvedValueOnce(
        new Response(JSON.stringify({ value: [] }), { status: 200 })
      );

    const client = new GraphUserClient(credential, fetchMock, 2);
    const users = await client.listUsers();

    expect(fetchMock).toHaveBeenCalledTimes(2);
    expect(users).toEqual([]);
  });
});

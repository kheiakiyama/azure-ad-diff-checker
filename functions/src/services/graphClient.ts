import { TokenCredential } from "@azure/identity";
import { EntraUser } from "../types";

const GRAPH_SCOPE = "https://graph.microsoft.com/.default";
const USER_SELECT_FIELDS = [
  "id",
  "displayName",
  "userPrincipalName",
  "mail",
  "userType",
  "accountEnabled",
  "department",
  "jobTitle",
  "createdDateTime",
].join(",");

const INITIAL_USERS_URL = `https://graph.microsoft.com/v1.0/users?$select=${USER_SELECT_FIELDS}&$top=999`;

interface GraphUsersResponse {
  value: Array<Partial<EntraUser> & { id: string; userPrincipalName: string }>;
  "@odata.nextLink"?: string;
}

export interface GraphClient {
  listUsers(): Promise<EntraUser[]>;
}

async function sleep(ms: number): Promise<void> {
  await new Promise((resolve) => setTimeout(resolve, ms));
}

export class GraphUserClient implements GraphClient {
  constructor(
    private readonly credential: TokenCredential,
    private readonly fetchFn: typeof fetch = fetch,
    private readonly maxRetries: number = 3
  ) {}

  async listUsers(): Promise<EntraUser[]> {
    const accessToken = await this.credential.getToken(GRAPH_SCOPE);
    if (!accessToken?.token) {
      throw new Error("Failed to acquire Microsoft Graph access token.");
    }

    const users: EntraUser[] = [];
    let nextUrl: string | undefined = INITIAL_USERS_URL;

    while (nextUrl) {
      const page = await this.fetchPageWithRetry(nextUrl, accessToken.token);
      for (const raw of page.value) {
        users.push({
          id: raw.id,
          displayName: raw.displayName ?? null,
          userPrincipalName: raw.userPrincipalName,
          mail: raw.mail ?? null,
          userType: raw.userType ?? null,
          accountEnabled:
            typeof raw.accountEnabled === "boolean" ? raw.accountEnabled : null,
          department: raw.department ?? null,
          jobTitle: raw.jobTitle ?? null,
          createdDateTime: raw.createdDateTime ?? null,
        });
      }
      nextUrl = page["@odata.nextLink"];
    }

    return users;
  }

  private async fetchPageWithRetry(
    url: string,
    bearerToken: string
  ): Promise<GraphUsersResponse> {
    let attempt = 0;

    while (true) {
      attempt += 1;
      const response = await this.fetchFn(url, {
        method: "GET",
        headers: {
          Authorization: `Bearer ${bearerToken}`,
          Accept: "application/json",
        },
      });

      if (response.ok) {
        return (await response.json()) as GraphUsersResponse;
      }

      const retryable =
        response.status === 429 ||
        (response.status >= 500 && response.status < 600);

      if (!retryable || attempt > this.maxRetries) {
        const body = await response.text().catch(() => "");
        throw new Error(
          `Microsoft Graph API request failed (${response.status}): ${body}`
        );
      }

      const retryAfterHeader = response.headers.get("Retry-After");
      const retryAfterSec = retryAfterHeader
        ? Number.parseInt(retryAfterHeader, 10)
        : Number.NaN;
      const delayMs = Number.isFinite(retryAfterSec)
        ? retryAfterSec * 1000
        : Math.min(1000 * 2 ** (attempt - 1), 10000);

      await sleep(delayMs);
    }
  }
}

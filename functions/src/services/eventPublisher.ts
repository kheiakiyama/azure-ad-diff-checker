import { EventGridPublisherClient } from "@azure/eventgrid";
import { TokenCredential } from "@azure/identity";
import { UserDiffEventData } from "../types";

export interface DiffEventPublisher {
  publish(data: UserDiffEventData): Promise<void>;
}

export class EventGridDiffPublisher implements DiffEventPublisher {
  private readonly client: EventGridPublisherClient<"EventGrid">;

  constructor(
    endpoint: string,
    credential: TokenCredential,
    private readonly eventType: string,
    _eventSource: string
  ) {
    this.client = new EventGridPublisherClient(
      endpoint,
      "EventGrid",
      credential
    );
  }

  async publish(data: UserDiffEventData): Promise<void> {
    await this.client.send([
      {
        eventType: this.eventType,
        subject: `tenants/${data.tenantId}/users`,
        dataVersion: "1.0",
        data,
      },
    ]);
  }
}

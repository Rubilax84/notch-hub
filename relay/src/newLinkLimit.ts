/** How many links one address may ask for in a minute. */
export interface NewLinkLimit {
  allows(request: Request): Promise<boolean>;
}

/** What is used of Cloudflare's rate limiting binding. */
export interface RateLimit {
  limit(asked: { key: string }): Promise<{ success: boolean }>;
}

/** Without the binding, or when it fails, everybody passes: the limit of a day stands behind it. */
export class AddressLimit implements NewLinkLimit {
  readonly #binding: RateLimit | undefined;

  constructor(binding: RateLimit | undefined) {
    this.#binding = binding;
  }

  async allows(request: Request): Promise<boolean> {
    try {
      const answer = await this.#binding?.limit({ key: request.headers.get("cf-connecting-ip") ?? "" });
      return answer?.success ?? true;
    } catch {
      return true;
    }
  }
}
